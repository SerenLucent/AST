import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// Pointer/keyboard hold only; never a toggle that can leave audio running.
class ReferenceToneButton extends StatefulWidget {
  const ReferenceToneButton({
    super.key,
    required this.enabled,
    required this.label,
    required this.hint,
    required this.note,
    required this.onStart,
    required this.onStop,
  });
  final bool enabled;
  final String label, hint, note;
  final VoidCallback onStart, onStop;
  @override
  State<ReferenceToneButton> createState() => _ReferenceToneButtonState();
}

class _ReferenceToneButtonState extends State<ReferenceToneButton>
    with WidgetsBindingObserver {
  bool _held = false;
  int? _pointer;
  Offset? _pointerOrigin;
  LogicalKeyboardKey? _key;
  Timer? _accessibleRelease;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _start() {
    if (!widget.enabled || _held) return;
    setState(() => _held = true);
    widget.onStart();
  }

  void _stop({bool rebuild = true}) {
    _pointer = null;
    _pointerOrigin = null;
    _key = null;
    _accessibleRelease?.cancel();
    if (!_held) return;
    if (rebuild) {
      setState(() => _held = false);
    } else {
      _held = false;
    }
    widget.onStop();
  }

  @override
  void didUpdateWidget(ReferenceToneButton old) {
    super.didUpdateWidget(old);
    if (!widget.enabled || old.note != widget.note) _stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _stop();
  }

  @override
  void deactivate() {
    // Removal may occur while the parent is building; no paint is needed.
    _stop(rebuild: false);
    super.deactivate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accessibleRelease?.cancel();
    if (_held) widget.onStop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      hint: widget.hint,
      value: widget.note,
      onTap:
          widget.enabled
              ? () {
                // Screen-reader activation has no pointer-up event: bounded audition.
                _start();
                _accessibleRelease?.cancel();
                _accessibleRelease = Timer(const Duration(seconds: 1), _stop);
              }
              : null,
      child: ExcludeSemantics(
        child: Focus(
          canRequestFocus: widget.enabled,
          onFocusChange: (focused) {
            if (!focused) _stop();
          },
          onKeyEvent: (_, event) {
            final key = event.logicalKey;
            if (key != LogicalKeyboardKey.space &&
                key != LogicalKeyboardKey.enter) {
              return KeyEventResult.ignored;
            }
            if (event is KeyDownEvent && _key == null) {
              _key = key;
              _start();
            }
            if (event is KeyUpEvent && _key == key) _stop();
            return KeyEventResult.handled;
          },
          child: Tooltip(
            message: widget.hint,
            // Tooltip's default long-press recognizer would cancel the hold.
            triggerMode: TooltipTriggerMode.manual,
            child: MouseRegion(
              cursor:
                  widget.enabled
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
              onExit: (_) => _stop(),
              child: Material(
                color: _held ? colors.secondaryContainer : Colors.transparent,
                shape: StadiumBorder(
                  side: BorderSide(
                    color:
                        widget.enabled
                            ? colors.outline
                            : colors.outline.withValues(alpha: .35),
                  ),
                ),
                child: Listener(
                  // InkWell.onTapDown waits for tap/scroll disambiguation.
                  // Start on physical contact; movement/cancel still ends audio.
                  onPointerDown: (event) {
                    if (!widget.enabled ||
                        _held ||
                        event.buttons != kPrimaryButton) {
                      return;
                    }
                    _pointer = event.pointer;
                    _pointerOrigin = event.position;
                    _start();
                  },
                  onPointerUp: (event) {
                    if (event.pointer == _pointer) _stop();
                  },
                  onPointerCancel: (event) {
                    if (event.pointer == _pointer) _stop();
                  },
                  onPointerMove: (event) {
                    if (event.pointer == _pointer &&
                        _pointerOrigin != null &&
                        (event.position - _pointerOrigin!).distance >
                            kTouchSlop) {
                      _stop();
                    }
                  },
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    canRequestFocus: false,
                    onTap: widget.enabled ? () {} : null,
                    onTapCancel: _stop,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _held ? Icons.volume_up : Icons.volume_up_outlined,
                            size: 16,
                            color:
                                widget.enabled
                                    ? colors.primary
                                    : colors.onSurface.withValues(alpha: .38),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              widget.label,
                              style: TextStyle(
                                color:
                                    widget.enabled
                                        ? colors.primary
                                        : colors.onSurface.withValues(
                                          alpha: .38,
                                        ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
