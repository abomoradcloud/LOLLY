import 'package:material_ui/material_ui.dart';

import 'design.dart';

class LollyBubble extends StatelessWidget {
  const LollyBubble({
    super.key,
    required this.line,
    required this.reduceMotion,
  });
  final String? line;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final message = line;
    final duration = reduceMotion || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return AnimatedSwitcher(
      duration: duration,
      layoutBuilder: (current, previous) => Stack(
        alignment: AlignmentDirectional.bottomStart,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .12),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: message == null
          ? const SizedBox.shrink(key: ValueKey('no-dialogue'))
          : Semantics(
              key: ValueKey(message),
              liveRegion: true,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0xffffeabf),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(12),
                    topRight: Radius.circular(12),
                    bottomLeft: Radius.circular(3),
                    bottomRight: Radius.circular(12),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Text(
                    message,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      color: plum,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
