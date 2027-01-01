import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => WidgetsApp(
      color: const Color(0xFFFFFFFF),
      builder: (_, __) => child,
    );

CarouselSlider _slider(
  CarouselSliderController controller, {
  Key? key,
  bool autoPlay = false,
  double viewportFraction = 0.8,
  void Function(int, CarouselPageChangedReason)? onPageChanged,
}) =>
    CarouselSlider(
      key: key,
      carouselController: controller,
      items: const [Text('First'), Text('Second'), Text('Third')],
      options: CarouselOptions(
        autoPlay: autoPlay,
        viewportFraction: viewportFraction,
        onPageChanged: onPageChanged,
      ),
    );

CarouselSliderState _state(WidgetTester tester) =>
    tester.state(find.byType(CarouselSlider, skipOffstage: false));

Future<void> _navigate(CarouselSliderController controller) async {
  await controller.nextPage();
  await controller.previousPage();
  await controller.animateToPage(2);
  controller.jumpToPage(1);
}

Future<void> _callWhileDetached(CarouselSliderController controller) async {
  await _navigate(controller);
  controller.startAutoPlay();
  controller.stopAutoPlay();
}

void main() {
  test('calls before attachment are harmless', () async {
    final controller = CarouselSliderController();
    await _callWhileDetached(controller);
    expect(controller.ready, isFalse);
  });

  testWidgets('replacing a controller transfers control of the current page',
      (tester) async {
    final first = CarouselSliderController();
    final second = CarouselSliderController();
    await tester.pumpWidget(_app(_slider(first, autoPlay: true)));
    first.jumpToPage(1);
    await tester.pump();
    final state = _state(tester);

    await tester.pumpWidget(_app(_slider(second, autoPlay: true)));
    expect(_state(tester), same(state));
    expect(first.ready, isFalse);
    expect(second.ready, isTrue);
    await _callWhileDetached(first);
    expect(state.timer!.isActive, isTrue);
    expect(state.pageController!.page, state.carouselState!.realPage + 1);
    second.jumpToPage(2);
    await tester.pump();
    expect(state.pageController!.page, state.carouselState!.realPage + 2);
  });

  testWidgets('onReady waits for the next attachment after disposal',
      (tester) async {
    final controller = CarouselSliderController();
    final firstReady = controller.onReady;
    await tester.pumpWidget(_app(_slider(controller)));
    await firstReady;
    expect(controller.ready, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(controller.ready, isFalse);
    var attached = false;
    controller.onReady.then((_) => attached = true);
    await _callWhileDetached(controller);
    await tester.pump();
    expect(attached, isFalse);
    await tester.pumpWidget(_app(_slider(controller)));
    expect(attached, isTrue);
    expect(controller.ready, isTrue);
  });

  testWidgets('disposing the old slider leaves the new attachment intact',
      (tester) async {
    final controller = CarouselSliderController();
    await tester.pumpWidget(_app(_slider(controller, key: UniqueKey())));
    await tester.pumpWidget(_app(_slider(controller, key: UniqueKey())));
    expect(controller.ready, isTrue);
    final state = _state(tester);
    controller.jumpToPage(1);
    await tester.pump();
    expect(state.pageController!.page, state.carouselState!.realPage + 1);
  });

  for (final clients in [0, 2]) {
    testWidgets('navigation skips a controller with $clients attached views',
        (tester) async {
      final controller = CarouselSliderController();
      final pages = PageController();
      addTearDown(pages.dispose);
      await tester.pumpWidget(_app(Stack(children: [
        _slider(controller, autoPlay: true),
        for (var i = 0; i < clients; i++)
          Offstage(child: PageView(controller: pages)),
      ])));
      expect(pages.positions, hasLength(clients));
      final state = _state(tester);
      final timer = state.timer;
      state.carouselState!.pageController = pages;
      await _navigate(controller);
      expect(state.timer, same(timer));
    });
  }

  testWidgets('next and previous skip navigation before layout',
      (tester) async {
    final controller = CarouselSliderController();
    final cover = OverlayEntry(
      opaque: true,
      builder: (_) => const SizedBox.expand(),
    );
    await tester.pumpWidget(_app(Overlay(initialEntries: [
      OverlayEntry(
        maintainState: true,
        builder: (_) => _slider(controller, autoPlay: true),
      ),
      cover,
    ])));
    final state = _state(tester);
    expect(state.pageController!.page, isNull);
    final timer = state.timer;
    await controller.nextPage();
    await controller.previousPage();
    expect(state.timer, same(timer));
    cover.remove();
    cover.dispose();
    await tester.pump();
    final navigation = controller.nextPage();
    await tester.pumpAndSettle();
    await navigation;
    expect(state.pageController!.page, state.carouselState!.realPage + 1);
  });

  testWidgets('null animation options use defaults and preserve wraparound',
      (tester) async {
    final controller = CarouselSliderController();
    final changes = <int>[];
    await tester.pumpWidget(_app(
        _slider(controller, autoPlay: true, onPageChanged: (index, reason) {
      expect(reason, CarouselPageChangedReason.controller);
      changes.add(index);
    })));
    final state = _state(tester);
    final start = state.carouselState!.realPage;
    state.changeMode(CarouselPageChangedReason.manual);

    Future<void> animate(Future<void> navigation, int expectedPage) async {
      expect(state.timer, isNull);
      await tester.pumpAndSettle();
      await navigation;
      expect(state.pageController!.page, expectedPage);
      expect(state.timer!.isActive, isTrue);
    }

    await animate(
        controller.previousPage(duration: null, curve: null), start - 1);
    await animate(controller.nextPage(duration: null, curve: null), start);
    await animate(
        controller.animateToPage(2, duration: null, curve: null), start - 1);
    expect(changes, [2, 0, 2]);
  });

  testWidgets('an old animation cannot restart autoplay on a new controller',
      (tester) async {
    final first = CarouselSliderController();
    final second = CarouselSliderController();
    await tester.pumpWidget(_app(_slider(first, autoPlay: true)));
    final navigation = first.animateToPage(1);
    await tester.pump();
    await tester.pumpWidget(_app(_slider(second, autoPlay: true)));
    second.stopAutoPlay();
    await tester.pumpAndSettle();
    await navigation;
    final state = _state(tester);
    expect(state.timer, isNull);
    second.startAutoPlay();
    expect(state.timer!.isActive, isTrue);
  });

  testWidgets('controller follows changes to the viewport fraction',
      (tester) async {
    final controller = CarouselSliderController();
    await tester.pumpWidget(_app(_slider(controller)));
    controller.jumpToPage(1);
    await tester.pump();
    await tester.pumpWidget(_app(_slider(controller, viewportFraction: 1)));
    final state = _state(tester);
    expect(state.pageController!.viewportFraction, 1);
    expect(state.pageController!.page, state.carouselState!.realPage + 1);
    controller.jumpToPage(2);
    await tester.pump();
    expect(state.pageController!.page, state.carouselState!.realPage + 2);
  });

  testWidgets('empty carousels ignore navigation without resetting autoplay',
      (tester) async {
    final controller = CarouselSliderController();
    await tester.pumpWidget(_app(CarouselSlider.builder(
      carouselController: controller,
      itemCount: 0,
      itemBuilder: (_, index, __) => Text('$index'),
      options: CarouselOptions(autoPlay: true),
    )));
    final state = _state(tester);
    final timer = state.timer;
    await _navigate(controller);
    expect(state.timer, same(timer));
    expect(state.pageController!.page, state.carouselState!.realPage);
  });

  testWidgets('disposal during navigation does not restart autoplay',
      (tester) async {
    final controller = CarouselSliderController();
    await tester.pumpWidget(_app(_slider(controller, autoPlay: true)));
    final state = _state(tester);
    expect(state.timer!.isActive, isTrue);
    final navigation = controller.nextPage();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(state.timer, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await navigation;
    expect(state.timer, isNull);
    expect(controller.ready, isFalse);
  });
}
