import 'package:flutter/material.dart';
import 'dms_app_bar.dart';

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  const CustomAppBar({super.key, required this.title, this.actions});

  final String title;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) =>
      DmsAppBar(title: title, actions: actions);

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}
