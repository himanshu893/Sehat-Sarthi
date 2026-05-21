import 'package:flutter/material.dart';

class DuotoneIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const DuotoneIcon({
    super.key,
    required this.icon,
    required this.color,
    this.size = 24.0,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Icon(
          icon,
          size: size,
          color: color.withOpacity(0.3),
        ),
        ClipRect(
          clipper: _HalfClipper(),
          child: Icon(
            icon,
            size: size,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _HalfClipper extends CustomClipper<Rect> {
  @override
  Rect getClip(Size size) {
    return Rect.fromLTWH(0, 0, size.width / 2, size.height);
  }

  @override
  bool shouldReclip(CustomClipper<Rect> oldClipper) => false;
}
