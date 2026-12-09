import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../services/api/api_service.dart';

class EmployeeAvatar extends StatefulWidget {
  const EmployeeAvatar({
    super.key,
    required this.user,
    required this.apiService,
    required this.radius,
    required this.backgroundColor,
    required this.iconColor,
    this.icon = Icons.person_outline,
  });

  final UserModel user;
  final ApiService apiService;
  final double radius;
  final Color backgroundColor;
  final Color iconColor;
  final IconData icon;

  @override
  State<EmployeeAvatar> createState() => _EmployeeAvatarState();
}

class _EmployeeAvatarState extends State<EmployeeAvatar> {
  late Future<Uint8List?> _image;

  @override
  void initState() {
    super.initState();
    _image = _loadImage();
  }

  @override
  void didUpdateWidget(covariant EmployeeAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.id != widget.user.id ||
        oldWidget.apiService != widget.apiService) {
      _image = _loadImage();
    }
  }

  Future<Uint8List?> _loadImage() async {
    try {
      return await widget.apiService.getEmployeeImage(user: widget.user);
    } on ApiException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _image,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      return CircleAvatar(
        radius: widget.radius,
        backgroundColor: widget.backgroundColor,
        backgroundImage: bytes == null ? null : MemoryImage(bytes),
        child: bytes == null
            ? Icon(
                widget.icon,
                color: widget.iconColor,
                size: widget.radius * 1.1,
              )
            : null,
      );
    },
  );
}
