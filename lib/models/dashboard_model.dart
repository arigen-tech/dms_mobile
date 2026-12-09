class DashboardCounts {
  const DashboardCounts(this.values);

  final Map<String, int> values;

  factory DashboardCounts.fromResponse(Map<String, dynamic> response) {
    final values = <String, int>{};

    void collect(Map<String, dynamic> map) {
      for (final entry in map.entries) {
        final value = entry.value;
        if (value is Map<String, dynamic>) {
          collect(value);
        } else if (value is num) {
          values[_normalize(entry.key)] = value.round();
        } else if (value is String) {
          final parsed = int.tryParse(value.replaceAll(',', '').trim());
          if (parsed != null) values[_normalize(entry.key)] = parsed;
        }
      }
    }

    collect(response);
    if (values.isEmpty) {
      throw const FormatException('Dashboard response contained no counts.');
    }
    return DashboardCounts(Map.unmodifiable(values));
  }

  int? count(String field) => values[_normalize(field)];

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

class DashboardMetric {
  const DashboardMetric(this.label, this.value, this.icon, this.color);

  final String label;
  final int value;
  final String icon;
  final int color;
}

class GraphData {
  const GraphData({
    required this.title,
    required this.labels,
    this.values = const [],
    this.series = const [],
    this.chartType = GraphChartType.bar,
    this.unit = 'Documents',
    this.year,
  });

  final String title;
  final List<String> labels;
  final List<double> values;
  final List<GraphSeries> series;
  final GraphChartType chartType;
  final String unit;
  final int? year;
}

enum GraphChartType { bar, line, radar, doughnut }

class GraphSeries {
  const GraphSeries({
    required this.name,
    required this.values,
    required this.color,
  });

  final String name;
  final List<double> values;
  final int color;
}

class DashboardApiData {
  const DashboardApiData({required this.graphs, required this.availableYears});

  final List<GraphData> graphs;
  final List<int> availableYears;
}

class EmployeeProfile {
  const EmployeeProfile({
    required this.name,
    required this.email,
    this.employeeCode,
    this.mobile,
    this.branchName,
    this.departmentName,
    this.branchId,
    this.departmentId,
    this.roleName,
    this.languageCode,
  });

  final String name;
  final String email;
  final String? employeeCode;
  final String? mobile;
  final String? branchName;
  final String? departmentName;
  final String? branchId;
  final String? departmentId;
  final String? roleName;
  final String? languageCode;

  EmployeeProfile copyWith({String? name, String? email, String? mobile}) =>
      EmployeeProfile(
        name: name ?? this.name,
        email: email ?? this.email,
        employeeCode: employeeCode,
        mobile: mobile ?? this.mobile,
        branchName: branchName,
        departmentName: departmentName,
        branchId: branchId,
        departmentId: departmentId,
        roleName: roleName,
        languageCode: languageCode,
      );

  factory EmployeeProfile.fromJson(Map<String, dynamic> json) {
    String? nestedName(String key) {
      final value = json[key];
      return value is Map<String, dynamic> ? value['name']?.toString() : null;
    }

    final role = json['role'];
    final language = json['language'];
    String? profileText(String key) {
      final value = json[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    String? profileId(String key) {
      final value = json[key];
      if (value is String || value is num) {
        final text = value.toString().trim();
        return text.isEmpty ? null : text;
      }
      return null;
    }

    String? nestedId(Iterable<String> keys, Iterable<String> idKeys) {
      for (final key in keys) {
        final value = json[key];
        if (value is! Map<String, dynamic>) continue;
        for (final idKey in idKeys) {
          final id = value[idKey];
          if (id is String || id is num) {
            final text = id.toString().trim();
            if (text.isNotEmpty) return text;
          }
        }
      }
      return null;
    }

    return EmployeeProfile(
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      employeeCode: json['employeeId']?.toString(),
      mobile: json['mobile']?.toString(),
      branchName: nestedName('branch') ?? profileText('branchName'),
      departmentName: nestedName('department') ?? profileText('departmentName'),
      branchId:
          profileId('branchId') ??
          nestedId(
            const ['branch', 'branchMaster'],
            const ['id', 'branchId', 'branchID', 'branchMasterId'],
          ),
      departmentId:
          profileId('departmentId') ??
          nestedId(
            const ['department', 'departmentMaster'],
            const ['id', 'departmentId', 'departmentID', 'departmentMasterId'],
          ),
      roleName: role is Map<String, dynamic> ? role['role']?.toString() : null,
      languageCode: language is Map<String, dynamic>
          ? language['code']?.toString()
          : null,
    );
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.createdOn,
    required this.isRead,
    this.type,
    this.detailedMessage,
  });

  final int id;
  final String title;
  final String message;
  final DateTime? createdOn;
  final bool isRead;
  final String? type;
  final String? detailedMessage;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawDate = json['createdOn'];
    final timestamp = rawDate is num
        ? DateTime.fromMillisecondsSinceEpoch(rawDate.toInt())
        : DateTime.tryParse(rawDate?.toString() ?? '');
    return AppNotification(
      id: int.tryParse('${json['id']}') ?? 0,
      title: json['title']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      createdOn: timestamp,
      isRead: json['read'] == true,
      type: json['type']?.toString(),
      detailedMessage: json['detailedMessage']?.toString(),
    );
  }
}
