import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _interval = Duration(seconds: 1);

Widget _app(Widget child) => WidgetsApp(
      color: const Color(0xFFFFFFFF),
      builder: (_, __) => child,
    );

CarouselSlider _slider({
  bool pauseAtEnd = false,
  void Function(int, CarouselPageChangedReason)? onPageChanged,
}) =>
    CarouselSlider(
      items: const [Text('First'), Text('Second')],
      options: CarouselOptions(
        autoPlay: true,
        autoPlayInterval: _interval,
        autoPlayAnimationDuration: const Duration(milliseconds: 100),
        enableInfiniteScroll: !pauseAtEnd,
        pauseAutoPlayInFiniteScroll: pauseAtEnd,
        onPageChanged: onPageChanged,
      ),
    );

CarouselSliderState _state(WidgetTester tester) =>
    tester.state(find.byType(CarouselSlider, skipOffstage: false));

class _InvalidPageController extends PageController {
  _InvalidPageController(this.page);

  @override
  final double page;
}

Future<void> _expectSkippedTick(
  WidgetTester tester,
  PageController controller, {
  int clients = 1,
}) async {
  addTearDown(controller.dispose);
  await tester.pumpWidget(_app(Stack(children: [
    _slider(),
    for (var i = 0; i < clients; i++)
      Offstage(child: PageView(controller: controller)),
  ])));
  expect(controller.positions, hasLength(clients));

  // Simulate a controller change between two ticks of the same timer.
  final state = _state(tester);
  state.carouselState!.pageController = controller;
  await tester.pump(_interval);
  expect(state.mode, CarouselPageChangedReason.controller);
  expect(state.timer!.isActive, isTrue);
}

void main() {
  testWidgets('autoplay skips a tick before layout and resumes when visible',
      (tester) async {
    final changes = <int>[];
    final cover = OverlayEntry(
      opaque: true,
      builder: (_) => const SizedBox.expand(),
    );
    await tester.pumpWidget(_app(Overlay(initialEntries: [
      OverlayEntry(
        maintainState: true,
        builder: (_) => _slider(onPageChanged: (index, reason) {
          expect(reason, CarouselPageChangedReason.timed);
          changes.add(index);
        }),
      ),
      cover,
    ])));

    final state = _state(tester);
    expect(state.pageController!.page, isNull);
    await tester.pump(_interval);
    expect(state.mode, CarouselPageChangedReason.controller);
    expect(changes, isEmpty);

    cover.remove();
    cover.dispose();
    await tester.pump();
    await tester.pump(_interval);
    await tester.pumpAndSettle();
    expect(changes, [1]);
    expect(state.mode, CarouselPageChangedReason.controller);
  });

  for (final clients in [0, 2]) {
    testWidgets('autoplay skips a controller with $clients attached views',
        (tester) async {
      await _expectSkippedTick(tester, PageController(), clients: clients);
    });
  }

  for (final value in [double.nan, double.infinity, double.negativeInfinity]) {
    testWidgets('autoplay skips a page value of $value', (tester) async {
      await _expectSkippedTick(tester, _InvalidPageController(value));
    });
  }

  testWidgets('autoplay waits for items before advancing', (tester) async {
    final changes = <int>[];
    Widget buildSlider(int count) => _app(CarouselSlider.builder(
          itemCount: count,
          itemBuilder: (_, index, __) => Text('$index'),
          options: CarouselOptions(
            autoPlay: true,
            autoPlayInterval: _interval,
            autoPlayAnimationDuration: const Duration(milliseconds: 100),
            onPageChanged: (index, _) => changes.add(index),
          ),
        ));

    await tester.pumpWidget(buildSlider(0));
    await tester.pump(_interval);
    await tester.pumpAndSettle();
    expect(changes, isEmpty);

    await tester.pumpWidget(buildSlider(2));
    await tester.pump(_interval);
    await tester.pumpAndSettle();
    expect(changes, [1]);
  });

  testWidgets('pausing on the last page preserves the previous reason',
      (tester) async {
    await tester.pumpWidget(_app(_slider(pauseAtEnd: true)));
    final state = _state(tester);
    await tester.pump(_interval);
    await tester.pumpAndSettle();
    expect(state.pageController!.page, 1);
    await tester.pump(_interval);
    expect(state.timer, isNull);
    expect(state.mode, CarouselPageChangedReason.controller);
  });

  testWidgets('disposing the slider cancels autoplay', (tester) async {
    await tester.pumpWidget(_app(_slider()));
    final timer = _state(tester).timer!;
    expect(timer.isActive, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(timer.isActive, isFalse);
    await tester.pump(_interval);
  });
}
