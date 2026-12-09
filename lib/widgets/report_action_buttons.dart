import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../services/attachment_opener.dart';

class ReportActionButtons extends StatefulWidget {
  const ReportActionButtons({
    super.key,
    required this.reports,
    required this.fileName,
    this.selectedReport,
    this.onView,
    this.onPrint,
    this.onExportExcel,
    this.pdfActionLabel = 'Print',
  });

  final List<Map<String, dynamic>> reports;
  final String fileName;
  final Map<String, dynamic>? selectedReport;
  final Future<void> Function()? onView;
  final Future<void> Function()? onPrint;
  final Future<void> Function()? onExportExcel;
  final String pdfActionLabel;

  @override
  State<ReportActionButtons> createState() => _ReportActionButtonsState();
}

class _ReportActionButtonsState extends State<ReportActionButtons> {
  bool _isViewing = false;
  bool _isPrinting = false;
  bool _isExporting = false;

  List<String> get _columns => widget.reports
      .expand((report) => report.keys)
      .toSet()
      .toList(growable: false);

  List<List<String>> get _rows => widget.reports
      .map(
        (report) => [for (final column in _columns) _cellValue(report[column])],
      )
      .toList(growable: false);

  String _cellValue(dynamic value) {
    if (value == null) return '';
    if (value is Map || value is List) return jsonEncode(value);
    return value.toString();
  }

  Future<void> _viewReport() async {
    final onView = widget.onView;
    if (onView == null || _isViewing || _isPrinting || _isExporting) return;
    setState(() => _isViewing = true);
    try {
      await onView();
    } on Exception catch (error) {
      _showMessage('Could not open the report: $error');
    } finally {
      if (mounted) setState(() => _isViewing = false);
    }
  }

  Future<void> _printReports() async {
    if (widget.reports.isEmpty || _isViewing || _isPrinting || _isExporting) {
      return;
    }
    setState(() => _isPrinting = true);
    try {
      if (widget.onPrint != null) {
        await widget.onPrint!();
        return;
      }
      final document = pw.Document();
      final headers = _columns;
      final rows = _rows;
      document.addPage(
        pw.MultiPage(
          pageFormat: headers.length > 5
              ? PdfPageFormat.a4.landscape
              : PdfPageFormat.a4,
          build: (context) => [
            pw.Header(
              level: 0,
              child: pw.Text(widget.fileName.replaceAll('_', ' ')),
            ),
            pw.TableHelper.fromTextArray(
              headers: headers,
              data: rows,
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding: const pw.EdgeInsets.all(4),
              border: pw.TableBorder.all(color: PdfColors.grey400, width: .5),
            ),
          ],
        ),
      );
      await Printing.layoutPdf(onLayout: (_) => document.save());
    } on Exception catch (error) {
      _showMessage('Could not print the reports: $error');
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _exportExcel() async {
    if (widget.reports.isEmpty || _isViewing || _isPrinting || _isExporting) {
      return;
    }
    setState(() => _isExporting = true);
    try {
      if (widget.onExportExcel != null) {
        await widget.onExportExcel!();
        return;
      }
      final bytes = createReportWorkbook(_columns, _rows);
      final baseName = widget.fileName
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')
          .replaceAll(RegExp(r'_+'), '_');
      final result = await openAttachmentFile(
        name: '${baseName.isEmpty ? 'report' : baseName}.xlsx',
        bytes: bytes,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (!mounted) return;
      _showMessage(
        result == AttachmentOpenResult.downloaded
            ? 'Excel report downloaded.'
            : 'Excel report opened.',
      );
    } on AttachmentOpenException catch (error) {
      _showMessage(error.message);
    } on Exception catch (error) {
      _showMessage('Could not export the reports: $error');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 8,
    children: [
      FilledButton.icon(
        key: const ValueKey('report-view-button'),
        onPressed:
            widget.selectedReport == null ||
                widget.onView == null ||
                _isViewing ||
                _isPrinting ||
                _isExporting
            ? null
            : _viewReport,
        icon: _isViewing
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.visibility_outlined),
        label: const Text('View'),
      ),
      FilledButton.icon(
        key: const ValueKey('report-print-button'),
        onPressed:
            widget.reports.isEmpty || _isViewing || _isPrinting || _isExporting
            ? null
            : _printReports,
        icon: _isPrinting
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.print_outlined),
        label: Text(widget.pdfActionLabel),
      ),
      FilledButton.icon(
        key: const ValueKey('report-export-excel-button'),
        onPressed:
            widget.reports.isEmpty || _isViewing || _isPrinting || _isExporting
            ? null
            : _exportExcel,
        icon: _isExporting
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.table_view_outlined),
        label: const Text('Export Excel'),
      ),
    ],
  );
}

Uint8List createReportWorkbook(List<String> headers, List<List<String>> rows) {
  if (headers.isEmpty) {
    throw ArgumentError.value(headers, 'headers', 'Must contain columns');
  }
  final archive = Archive()
    ..addFile(
      ArchiveFile.string(
        '[Content_Types].xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
            '</Types>',
      ),
    )
    ..addFile(
      ArchiveFile.string(
        '_rels/.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            '</Relationships>',
      ),
    )
    ..addFile(
      ArchiveFile.string(
        'xl/workbook.xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<sheets><sheet name="Reports" sheetId="1" r:id="rId1"/></sheets>'
            '</workbook>',
      ),
    )
    ..addFile(
      ArchiveFile.string(
        'xl/_rels/workbook.xml.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
            '</Relationships>',
      ),
    );

  final xmlRows = <String>[
    _worksheetRow(1, headers),
    for (var index = 0; index < rows.length; index++)
      _worksheetRow(index + 2, rows[index]),
  ].join();
  archive.addFile(
    ArchiveFile.string(
      'xl/worksheets/sheet1.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData>$xmlRows</sheetData>'
          '</worksheet>',
    ),
  );
  return ZipEncoder().encodeBytes(archive);
}

String _worksheetRow(int rowIndex, List<String> values) {
  final cells = <String>[];
  for (var index = 0; index < values.length; index++) {
    final cell = _xmlEscape(values[index]);
    cells.add(
      '<c r="${_columnName(index + 1)}$rowIndex" t="inlineStr">'
      '<is><t xml:space="preserve">$cell</t></is></c>',
    );
  }
  return '<row r="$rowIndex">${cells.join()}</row>';
}

String _columnName(int index) {
  var number = index;
  final letters = StringBuffer();
  while (number > 0) {
    final remainder = (number - 1) % 26;
    letters.writeCharCode(65 + remainder);
    number = (number - 1) ~/ 26;
  }
  return String.fromCharCodes(letters.toString().runes.toList().reversed);
}

String _xmlEscape(String value) {
  final valid = String.fromCharCodes(
    value.runes.where(
      (codePoint) =>
          codePoint == 0x9 ||
          codePoint == 0xA ||
          codePoint == 0xD ||
          (codePoint >= 0x20 && codePoint <= 0xD7FF ||
              codePoint >= 0xE000 && codePoint <= 0xFFFD ||
              codePoint >= 0x10000 && codePoint <= 0x10FFFF),
    ),
  );
  return valid
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
