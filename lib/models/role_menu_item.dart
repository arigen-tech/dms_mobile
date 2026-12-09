class RoleMenuItem {
  const RoleMenuItem({
    required this.appId,
    required this.name,
    required this.url,
    required this.serialNo,
    required this.children,
  });

  final String appId;
  final String name;
  final String url;
  final int serialNo;
  final List<RoleMenuItem> children;

  factory RoleMenuItem.fromJson(Map<String, dynamic> json) {
    final children = json['children'];
    if (children != null && children is! List) {
      throw const FormatException('Sidebar children must be a list.');
    }
    final items =
        (children as List? ?? const []).map((child) {
            if (child is! Map<String, dynamic>) {
              throw const FormatException('Invalid sidebar child item.');
            }
            return RoleMenuItem.fromJson(child);
          }).toList()
          ..sort((first, second) => first.serialNo.compareTo(second.serialNo));
    final name = json['name']?.toString().trim() ?? '';
    final url = json['url']?.toString().trim() ?? '';
    if (name.isEmpty || url.isEmpty) {
      throw const FormatException('Sidebar item is missing its name or URL.');
    }
    return RoleMenuItem(
      appId: json['appId']?.toString() ?? '',
      name: name,
      url: url,
      serialNo: int.tryParse('${json['serialNo']}') ?? 0,
      children: List.unmodifiable(items),
    );
  }

  static List<RoleMenuItem> parseResponse(dynamic response) {
    final items = response is Map<String, dynamic>
        ? response['response']
        : response;
    if (items is! List) {
      throw const FormatException('Sidebar response must contain a list.');
    }
    final parsed =
        items.map((item) {
            if (item is! Map<String, dynamic>) {
              throw const FormatException('Invalid sidebar item.');
            }
            return RoleMenuItem.fromJson(item);
          }).toList()
          ..sort((first, second) => first.serialNo.compareTo(second.serialNo));
    return List.unmodifiable(parsed);
  }

  static Set<String> urlsIn(Iterable<RoleMenuItem> items) {
    final urls = <String>{};
    void collect(Iterable<RoleMenuItem> nodes) {
      for (final item in nodes) {
        final url = item.url.toLowerCase();
        if (url.isNotEmpty && url != '#') urls.add(url);
        collect(item.children);
      }
    }

    collect(items);
    return Set.unmodifiable(urls);
  }
}
