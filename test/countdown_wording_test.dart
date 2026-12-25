import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';

/// The four wordings and the four Arabic plural forms (#101).
void main() {
  test('today and tomorrow have their own words', () {
    expect(countdownWording(0), 'النهاردة');
    expect(countdownWording(1), 'بكرة');
  });

  test('one day is يوم with no digit', () {
    expect(arabicDayCount(1), 'يوم');
    expect(countdownWording(2), 'باقي يومين');
  });

  test('two days is يومين with no digit', () {
    expect(arabicDayCount(2), 'يومين');
  });

  test('three to ten takes أيام', () {
    expect(countdownWording(3), 'باقي 3 أيام');
    expect(countdownWording(10), 'باقي 10 أيام');
  });

  test('eleven and up goes back to يوم', () {
    expect(countdownWording(11), 'باقي 11 يوم');
    expect(countdownWording(12), 'باقي 12 يوم');
    expect(countdownWording(100), 'باقي 100 يوم');
  });

  test('a passed date says how long ago, in the same plural forms', () {
    expect(countdownWording(-1), 'فات يوم');
    expect(countdownWording(-2), 'فات يومين');
    expect(countdownWording(-3), 'فات 3 أيام');
    expect(countdownWording(-10), 'فات 10 أيام');
    expect(countdownWording(-11), 'فات 11 يوم');
  });
}
