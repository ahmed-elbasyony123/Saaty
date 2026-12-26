import 'package:flutter/material.dart';

import '../services/haptic_service.dart';

/// Coordinates open [SwipeRevealDelete] rows so at most one row stays revealed
/// at a time inside a [SwipeRevealScope].
class SwipeRevealController extends ChangeNotifier {
  Object? _openId;

  Object? get openId => _openId;

  void open(Object id) {
    if (_openId == id) return;
    _openId = id;
    notifyListeners();
  }

  void close([Object? id]) {
    if (_openId == null) return;
    if (id != null && _openId != id) return;
    _openId = null;
    notifyListeners();
  }
}

/// Provides a [SwipeRevealController] to descendant [SwipeRevealDelete] widgets.
class SwipeRevealScope extends InheritedNotifier<SwipeRevealController> {
  const SwipeRevealScope({
    super.key,
    required SwipeRevealController controller,
    required super.child,
  }) : super(notifier: controller);

  static SwipeRevealController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<SwipeRevealScope>()
        ?.notifier;
  }
}

/// TickTick-style swipe-then-click delete wrapper.
///
/// Swiping horizontally in either direction slides [child] aside to reveal a
/// red delete button. Swiping never deletes immediately: the user must tap the
/// revealed button to confirm deletion, or tap the shifted row to close it.
class SwipeRevealDelete extends StatefulWidget {
  const SwipeRevealDelete({
    super.key,
    required this.itemId,
    required this.child,
    required this.onDelete,
    this.actionWidth = 84,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.deleteLabel = 'حذف',
    this.deleteButtonKey,
    this.enabled = true,
  });

  final Object itemId;
  final Widget child;
  final VoidCallback onDelete;
  final double actionWidth;
  final BorderRadius borderRadius;
  final String deleteLabel;
  final Key? deleteButtonKey;
  final bool enabled;

  @override
  State<SwipeRevealDelete> createState() => _SwipeRevealDeleteState();
}

class _SwipeRevealDeleteState extends State<SwipeRevealDelete>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  Animation<double>? _offsetAnim;
  SwipeRevealController? _scope;
  double _offset = 0;
  int _dragStartSide = 0;

  bool get _isOpen => _offset.abs() >= widget.actionWidth - 1.0;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(_onAnimTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextScope = SwipeRevealScope.maybeOf(context);
    if (nextScope != _scope) {
      _scope?.removeListener(_onScopeChanged);
      _scope = nextScope;
      _scope?.addListener(_onScopeChanged);
    }
  }

  @override
  void didUpdateWidget(covariant SwipeRevealDelete oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _offset != 0) {
      _offset = 0;
      _animController.stop();
    }
  }

  @override
  void dispose() {
    _scope?.removeListener(_onScopeChanged);
    _animController.removeListener(_onAnimTick);
    _animController.dispose();
    super.dispose();
  }

  void _onScopeChanged() {
    if (!mounted) return;
    if (_scope?.openId != widget.itemId && _offset != 0) {
      _animateTo(0);
    }
  }

  void _onAnimTick() {
    final anim = _offsetAnim;
    if (anim == null || !mounted) return;
    setState(() => _offset = anim.value);
  }

  void _animateTo(double target) {
    _animController.stop();
    if ((_offset - target).abs() < 0.5) {
      if (mounted && _offset != target) {
        setState(() => _offset = target);
      }
      return;
    }
    _offsetAnim = Tween<double>(
      begin: _offset,
      end: target,
    ).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _animController.forward(from: 0);
  }

  void _close() {
    _scope?.close(widget.itemId);
    _animateTo(0);
  }

  void _handleDelete() {
    HapticService.medium();
    _scope?.close(widget.itemId);
    _animController.stop();
    if (mounted) {
      setState(() => _offset = 0);
    }
    widget.onDelete();
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    _animController.stop();
    _dragStartSide = _offset > 0 ? 1 : (_offset < 0 ? -1 : 0);
    _scope?.open(widget.itemId);
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    final delta = details.delta.dx;
    if (delta == 0) return;
    final next = _offset + delta;
    final double clamped;
    if (_dragStartSide > 0) {
      clamped = next.clamp(0.0, widget.actionWidth);
    } else if (_dragStartSide < 0) {
      clamped = next.clamp(-widget.actionWidth, 0.0);
    } else {
      clamped = next.clamp(-widget.actionWidth, widget.actionWidth);
    }
    if (clamped != _offset) {
      setState(() => _offset = clamped);
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    final vx = details.velocity.pixelsPerSecond.dx;
    final absOffset = _offset.abs();
    final flungOpen = (_offset > 0 && vx > 260) || (_offset < 0 && vx < -260);
    final flungClosed = (_offset > 0 && vx < -260) || (_offset < 0 && vx > 260);
    final shouldOpen = !flungClosed &&
        (flungOpen || absOffset >= widget.actionWidth * 0.42);

    if (shouldOpen && _offset != 0) {
      final sign = _offset >= 0 ? 1.0 : -1.0;
      _scope?.open(widget.itemId);
      _animateTo(sign * widget.actionWidth);
    } else {
      _scope?.close(widget.itemId);
      _animateTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Stack(
        children: [
          if (_offset.abs() > 0.5)
            Positioned.fill(
              child: ColoredBox(
                color: const Color(0xFFDC2626),
                child: Align(
                  alignment: _offset > 0
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: SizedBox(
                    width: widget.actionWidth,
                    height: double.infinity,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: widget.deleteButtonKey,
                        onTap: _handleDelete,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.delete_outline_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.deleteLabel,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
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
          Transform.translate(
            offset: Offset(_offset, 0),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _isOpen ? _close : null,
              onHorizontalDragStart: _onHorizontalDragStart,
              onHorizontalDragUpdate: _onHorizontalDragUpdate,
              onHorizontalDragEnd: _onHorizontalDragEnd,
              child: IgnorePointer(
                ignoring: _isOpen,
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
