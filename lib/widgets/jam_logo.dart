import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Marca do JamPipe: um bloco laranja com play e o nome "JamPipe".
class JamLogo extends StatelessWidget {
  const JamLogo({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [JamColors.primary, JamColors.amber],
            ),
            borderRadius: BorderRadius.circular(size * 0.3),
            boxShadow: [
              BoxShadow(
                color: JamColors.primary.withValues(alpha: 0.28),
                blurRadius: size * 0.45,
                offset: Offset(0, size * 0.12),
              ),
            ],
          ),
          child: Icon(
            Icons.play_arrow_rounded,
            color: JamColors.onPrimary,
            size: size * 0.72,
          ),
        ),
        SizedBox(width: size * 0.28),
        Text.rich(
          TextSpan(
            semanticsLabel: 'JamPipe',
            children: [
              TextSpan(
                text: 'Jam',
                style: TextStyle(color: JamColors.text),
              ),
              TextSpan(
                text: 'Pipe',
                style: TextStyle(color: JamColors.primary),
              ),
            ],
          ),
          style: TextStyle(
            fontSize: size * 0.62,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            height: 1,
          ),
        ),
      ],
    );
  }
}
