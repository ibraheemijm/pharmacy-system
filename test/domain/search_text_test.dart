import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/domain/search_text.dart';

void main() {
  test('folds Arabic letter variants', () {
    expect(normalizeSearch('أموكسيسيلين'), 'اموكسيسيلين');
    expect(normalizeSearch('إبراهيم آدم'), 'ابراهيم ادم');
    expect(normalizeSearch('على'), 'علي');
    expect(normalizeSearch('مسكنة'), 'مسكنه');
    expect(normalizeSearch('مؤتمر'), 'موتمر');
    expect(normalizeSearch('رئيس'), 'رييس');
  });

  test('drops diacritics and tatweel', () {
    expect(normalizeSearch('مُسَكِّنَة'), 'مسكنه');
    expect(normalizeSearch('بـــاراسيتامول'), 'باراسيتامول');
  });

  test('lower-cases, trims and collapses whitespace', () {
    expect(normalizeSearch('  PANADOL   Extra '), 'panadol extra');
  });

  test('converts Arabic-Indic digits', () {
    expect(normalizeSearch('باراسيتامول ٥٠٠'), 'باراسيتامول 500');
  });

  test('buildSearchKey joins the available parts', () {
    expect(
      buildSearchKey(
        name: 'بنادول',
        tradeName: 'Panadol',
        activeIngredient: 'Paracetamol',
      ),
      'بنادول panadol paracetamol',
    );
    expect(buildSearchKey(name: 'Aspirin'), 'aspirin');
  });
}
