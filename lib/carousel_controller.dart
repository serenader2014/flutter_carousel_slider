import 'dart:async';

import 'package:flutter/material.dart';

import 'carousel_options.dart';
import 'carousel_state.dart';
import 'utils.dart';

/// Controls a carousel. Calls made while detached are ignored.
///
/// Animated navigation defaults to 300 milliseconds and [Curves.linear]
/// when the duration or curve is omitted or null.
abstract class CarouselSliderController {
  /// Whether a slider is currently attached to this controller.
  bool get ready;

  /// Completes when a slider is attached. After detachment, read this again
  /// to wait for the next attachment.
  Future<Null> get onReady;

  /// Animates to the next page if the current page has been laid out.
  Future<void> nextPage({Duration? duration, Curve? curve});

  /// Animates to the previous page if the current page has been laid out.
  Future<void> previousPage({Duration? duration, Curve? curve});

  void jumpToPage(int page);

  Future<void> animateToPage(int page, {Duration? duration, Curve? curve});

  void startAutoPlay();

  void stopAutoPlay();

  factory CarouselSliderController() => CarouselSliderControllerImpl();
}

class CarouselSliderControllerImpl implements CarouselSliderController {
  Completer<Null> _readyCompleter = Completer<Null>();

  CarouselState? _state;

  set state(CarouselState? state) {
    _state = state;
    if (state == null) {
      if (_readyCompleter.isCompleted) _readyCompleter = Completer<Null>();
    } else if (!_readyCompleter.isCompleted) {
      _readyCompleter.complete();
    }
  }

  // A new slider can attach before the old slider is disposed.
  void detach(CarouselState? state) {
    if (identical(_state, state)) this.state = null;
  }

  @override
  bool get ready => _state != null;

  @override
  Future<Null> get onReady => _readyCompleter.future;

  PageController? get _attachedController {
    final state = _state;
    final controller = state?.pageController;
    if (controller == null ||
        controller.positions.length != 1 ||
        (state?.itemCount ?? 0) == 0) {
      return null;
    }
    return controller;
  }

  @override
  Future<void> nextPage({Duration? duration, Curve? curve}) =>
      _animate(1, duration, curve, relative: true);

  @override
  Future<void> previousPage({Duration? duration, Curve? curve}) =>
      _animate(-1, duration, curve, relative: true);

  /// Changes which page is displayed in the controlled [CarouselSlider].
  ///
  /// Jumps the page position from its current value to the given value,
  /// without animation, and without checking if the new value is in range.
  void jumpToPage(int page) {
    final state = _state;
    final controller = _attachedController;
    if (state == null || controller == null) return;

    final current = controller.page;
    if (current != null && !current.isFinite) return;
    final target = _targetPage(state, current?.toInt() ?? state.realPage, page);
    state.changeMode(CarouselPageChangedReason.controller);
    controller.jumpToPage(target);
  }

  /// Animates the controlled [CarouselSlider] from the current page to the given page.
  ///
  /// The animation lasts for the given duration and follows the given curve.
  /// The returned [Future] resolves when the animation completes.
  Future<void> animateToPage(int page, {Duration? duration, Curve? curve}) =>
      _animate(page, duration, curve, relative: false);

  Future<void> _animate(int page, Duration? duration, Curve? curve,
      {required bool relative}) async {
    final state = _state;
    final controller = _attachedController;
    if (state == null || controller == null) return;

    final current = controller.page;
    if (current != null && !current.isFinite) return;
    final int target;
    if (relative) {
      // Match PageController.nextPage and previousPage once layout is ready.
      if (current == null) return;
      target = current.round() + page;
    } else {
      target = _targetPage(state, current?.toInt() ?? state.realPage, page,
          animate: true);
    }

    final pause = state.options.pauseAutoPlayOnManualNavigate;
    if (pause) state.onResetTimer();
    state.changeMode(CarouselPageChangedReason.controller);
    try {
      await controller.animateToPage(target,
          duration: duration ?? const Duration(milliseconds: 300),
          curve: curve ?? Curves.linear);
    } finally {
      // The controller may have been detached or rebound during the animation.
      if (pause &&
          identical(_state, state) &&
          identical(state.pageController, controller)) {
        state.onResumeTimer();
      }
    }
  }

  int _targetPage(CarouselState state, int currentPage, int page,
      {bool animate = false}) {
    final count = state.itemCount;
    final index =
        getRealIndex(currentPage, state.realPage - state.initialPage, count);
    var movement = page - index;
    if (animate &&
        state.options.enableInfiniteScroll &&
        count != null &&
        state.options.animateToClosest) {
      if (movement.abs() > (movement + count).abs()) {
        movement += count;
      } else if (movement.abs() > (movement - count).abs()) {
        movement -= count;
      }
    }
    return currentPage + movement;
  }

  /// Starts the controlled [CarouselSlider] autoplay.
  ///
  /// The carousel will only autoPlay if the [autoPlay] parameter
  /// in [CarouselOptions] is true.
  void startAutoPlay() {
    _state?.onResumeTimer();
  }

  /// Stops the controlled [CarouselSlider] from autoplaying.
  ///
  /// This is a more on-demand way of doing this. Use the [autoPlay]
  /// parameter in [CarouselOptions] to specify the autoPlay behaviour of the carousel.
  void stopAutoPlay() {
    _state?.onResetTimer();
  }
}
