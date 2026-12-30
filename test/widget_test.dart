import 'package:fajr_alarm/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('needsProof: fajr/followup/test only', () {
    expect(needsProof(100), isTrue);
    expect(needsProof(199), isTrue);
    expect(needsProof(followUpId), isTrue);
    expect(needsProof(testId), isTrue);
    expect(needsProof(200), isFalse);
    expect(needsProof(524), isFalse);
  });
  test('clock format', () {
    expect(clock(DateTime(2026, 1, 1, 5, 7)), '5:07 ص');
    expect(clock(DateTime(2026, 1, 1, 12, 30)), '12:30 م');
    expect(clock(DateTime(2026, 1, 1, 0, 5)), '12:05 ص');
  });
  test('egyptian prayer times Mansoura ordered', () {
    final t = timesFor(DateTime(2026, 12, 30), 31.04, 31.38);
    expect(t.length, 5);
    for (var i = 1; i < 5; i++) {
      expect(t[i].isAfter(t[i - 1]), isTrue, reason: 'order $i');
    }
    // TZ-agnostic: Fajr->Maghrib span late Dec Mansoura ~11.7h
    final span = t[3].difference(t[0]).inMinutes;
    expect(span, inInclusiveRange(660, 750));
  });
}
