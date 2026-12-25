import 'package:dhuwitku/features/dashboard/domain/dashboard_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const s = DashboardSection.values;

  test('default layout shows every section in the original order', () {
    final layout = DashboardLayout.decode(null);
    expect(layout.order, s);
    expect(layout.visible, s);
    expect(layout.isStandard, isTrue);
  });

  test('move puts the section at the target index', () {
    final down = DashboardLayout.standard.move(0, 2); // assistant -> after quick actions
    expect(down.order.take(3), [DashboardSection.balance, DashboardSection.quickActions, DashboardSection.assistant]);
    final up = DashboardLayout.standard.move(s.indexOf(DashboardSection.recent), 0); // recent -> top
    expect(up.order.first, DashboardSection.recent);
    expect(up.order.length, s.length);
  });

  test('hidden sections keep their place but are not visible', () {
    final layout = DashboardLayout.standard.toggle(DashboardSection.assistant, visible: false);
    expect(layout.order, s);
    expect(layout.visible, isNot(contains(DashboardSection.assistant)));
    expect(layout.isStandard, isFalse);
    expect(layout.toggle(DashboardSection.assistant, visible: true).isStandard, isTrue);
  });

  test('encode/decode round-trips order and hidden sections', () {
    final layout = DashboardLayout.standard
        .move(s.indexOf(DashboardSection.recent), 0)
        .toggle(DashboardSection.monthlySummary, visible: false);
    final restored = DashboardLayout.decode(layout.encode());
    expect(restored, layout);
    expect(restored.isHidden(DashboardSection.monthlySummary), isTrue);
  });

  test('decode skips unknown and duplicate names and appends missing sections', () {
    final layout = DashboardLayout.decode('recent,-balance,bogus,recent');
    expect(layout.order.take(2), [DashboardSection.recent, DashboardSection.balance]);
    expect(layout.order.toSet(), s.toSet());
    expect(layout.order.length, s.length);
    expect(layout.hidden, {DashboardSection.balance});
  });
}
