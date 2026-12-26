import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'mark.dart';

/// A translucent sibling above the viewer. Enter the gesture arena first
/// for tools only. Touch and wheel events still reach the PDF viewer.
class ToolInput extends StatefulWidget {
  const ToolInput({
    super.key,
    required this.tool,
    required this.start,
    required this.move,
    required this.end,
    required this.cancel,
    required this.touch,
  });
  final Tool tool;
  final void Function(Tool, Offset) start;
  final ValueChanged<Offset> move, end;
  final VoidCallback cancel, touch;

  @override
  State<ToolInput> createState() => _ToolInputState();
}

class _Claim extends GestureRecognizer {
  late bool Function(PointerDownEvent) claim;
  final _pendingTouches = <int, GestureArenaEntry>{};

  @override
  String get debugDescription => 'tool_claim';

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    final entry = GestureBinding.instance.gestureArena.add(event.pointer, this);
    if (claim(event)) {
      entry.resolve(GestureDisposition.accepted);
      return;
    }
    if (event.kind == PointerDeviceKind.touch) {
      _pendingTouches[event.pointer] = entry;
      GestureBinding.instance.pointerRouter.addRoute(
        event.pointer,
        _handleTouch,
      );
    } else {
      entry.resolve(GestureDisposition.rejected);
    }
  }

  void _handleTouch(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _releaseTouch(event.pointer, GestureDisposition.rejected);
    }
  }

  void _releaseTouch(int pointer, GestureDisposition disposition) {
    final entry = _pendingTouches.remove(pointer);
    if (entry != null) {
      GestureBinding.instance.pointerRouter.removeRoute(pointer, _handleTouch);
      entry.resolve(disposition);
    }
  }

  void takeOverTouches() {
    for (final pointer in _pendingTouches.keys.toList()) {
      _releaseTouch(pointer, GestureDisposition.accepted);
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (_pendingTouches.remove(pointer) != null) {
      GestureBinding.instance.pointerRouter.removeRoute(pointer, _handleTouch);
    }
  }

  @override
  void rejectGesture(int pointer) {
    if (_pendingTouches.remove(pointer) != null) {
      GestureBinding.instance.pointerRouter.removeRoute(pointer, _handleTouch);
    }
  }

  @override
  void dispose() {
    for (final pointer in _pendingTouches.keys.toList()) {
      GestureBinding.instance.pointerRouter.removeRoute(pointer, _handleTouch);
    }
    _pendingTouches.clear();
    super.dispose();
  }
}

class _ToolInputState extends State<ToolInput> {
  int? active;
  _Claim? recognizer;
  final fingers = <int>{};

  bool claim(PointerDownEvent event) {
    return switch (event.kind) {
      PointerDeviceKind.touch => active != null,
      PointerDeviceKind.invertedStylus => true,
      PointerDeviceKind.stylus => widget.tool != Tool.read,
      PointerDeviceKind.mouse =>
        widget.tool != Tool.read && event.buttons == kPrimaryMouseButton,
      _ => false,
    };
  }

  void down(PointerDownEvent e) {
    if (e.kind == PointerDeviceKind.touch) fingers.add(e.pointer);
    if (active != null) return;
    if (!claim(e)) {
      widget.touch();
      return;
    }
    active = e.pointer;
    // Synchronously evict pre-slop palm touches from the gesture arena and
    // cancel any already-accepted touch stream before the viewer sees this down.
    recognizer?.takeOverTouches();
    final cancelled = fingers.toList();
    fingers.clear();
    for (final id in cancelled) {
      GestureBinding.instance.cancelPointer(id);
    }
    widget.start(
      e.kind == PointerDeviceKind.invertedStylus ? Tool.erase : widget.tool,
      e.localPosition,
    );
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.translucent,
    gestures: {
      _Claim: GestureRecognizerFactoryWithHandlers<_Claim>(_Claim.new, (g) {
        g.claim = claim;
        recognizer = g;
      }),
    },
    child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: down,
      onPointerMove: (e) {
        if (e.pointer == active) widget.move(e.localPosition);
      },
      onPointerCancel: (e) {
        fingers.remove(e.pointer);
        if (active == e.pointer) {
          active = null;
          widget.cancel();
        }
      },
      onPointerUp: (e) {
        fingers.remove(e.pointer);
        if (active == e.pointer) {
          active = null;
          widget.end(e.localPosition);
        }
      },
      child: const SizedBox.expand(),
    ),
  );
}
