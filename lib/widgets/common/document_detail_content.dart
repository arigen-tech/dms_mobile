import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import 'page_header.dart';

String formatDocumentDetailDate(String? value) {
  if (value == null || value.trim().isEmpty) return value ?? '—';
  final trimmed = value.trim();
  final numericDate = int.tryParse(trimmed);
  final parsed = numericDate == null
      ? DateTime.tryParse(trimmed)
      : DateTime.fromMillisecondsSinceEpoch(
          trimmed.length <= 10 ? numericDate * 1000 : numericDate,
        );
  if (parsed == null) return trimmed;
  final date = parsed.toLocal();
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}

String formatDocumentDateTime(DateTime value) =>
    formatDocumentDetailDate(value.toIso8601String());

class DocumentDetailField {
  const DocumentDetailField({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String? value;
  final IconData icon;
}

class DocumentDetailContent extends StatelessWidget {
  const DocumentDetailContent({
    super.key,
    required this.title,
    required this.fileNumber,
    required this.subtitle,
    required this.icon,
    required this.statusLabel,
    required this.statusColor,
    required this.fileCount,
    required this.fields,
    required this.qrContent,
    required this.attachments,
    this.afterAttachments = const [],
  });

  final String title;
  final String fileNumber;
  final String subtitle;
  final IconData icon;
  final String statusLabel;
  final Color statusColor;
  final int fileCount;
  final List<DocumentDetailField> fields;
  final Widget qrContent;
  final List<Widget> attachments;
  final List<Widget> afterAttachments;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
    children: [
      PageHeader(
        title: title,
        subtitle: subtitle,
        icon: icon,
        trailing: CountBadge(
          label: 'FILES',
          value: '$fileCount',
          color: statusColor,
        ),
      ),
      const SizedBox(height: 14),
      _DocumentIdentityHeader(
        title: title,
        fileNumber: fileNumber,
        statusLabel: statusLabel,
        statusColor: statusColor,
      ),
      const SizedBox(height: 14),
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.description_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Document information',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 640 ? 3 : 2;
                  const gap = 10.0;
                  final itemWidth =
                      (constraints.maxWidth - gap * (columns - 1)) / columns;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: fields
                        .map(
                          (field) => SizedBox(
                            width: itemWidth,
                            child: _DetailField(field: field),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: const ValueKey('document-qr-section'),
            leading: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.qr_code_2_rounded,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            title: Text(
              'QR Code',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('Scan to identify this document'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                child: Center(child: qrContent),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(
            child: Text(
              'Attached Files',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${attachments.length}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (attachments.isEmpty)
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: const ListTile(
            minTileHeight: 72,
            leading: Icon(Icons.folder_open_outlined),
            title: Text('No attached files'),
          ),
        )
      else
        ...attachments,
      if (afterAttachments.isNotEmpty) ...[
        const SizedBox(height: 20),
        ...afterAttachments,
      ],
    ],
  );
}

class _DocumentIdentityHeader extends StatelessWidget {
  const _DocumentIdentityHeader({
    required this.title,
    required this.fileNumber,
    required this.statusLabel,
    required this.statusColor,
  });

  final String title;
  final String fileNumber;
  final String statusLabel;
  final Color statusColor;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '$title, file number $fileNumber, $statusLabel',
    child: Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(17),
            ),
            child: const Icon(
              Icons.description_outlined,
              color: Colors.white,
              size: 27,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'File No. $fileNumber',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _DetailField extends StatelessWidget {
  const _DetailField({required this.field});

  final DocumentDetailField field;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final value = field.value?.trim().isNotEmpty == true
        ? field.value!.trim()
        : '—';
    return Semantics(
      container: true,
      label: '${field.label}: $value',
      child: Container(
        constraints: const BoxConstraints(minHeight: 82),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(field.icon, size: 16, color: colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    field.label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
