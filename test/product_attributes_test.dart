import 'package:flutter_test/flutter_test.dart';
import 'package:yokomarket/models/product.dart';
import 'package:yokomarket/models/product_attributes.dart';

Product _p(String title, {String category = '', String size = ''}) => Product(
  id: title,
  title: title,
  description: '',
  price: 1000,
  imageUrl: '',
  category: category,
  packageInfo: size,
  size: size,
);

void main() {
  test('diapers: size and weight range from the name', () {
    expect(
      ProductAttributes.of(
        _p(
          'L54 Подгузники детские "YokoSun" (9-13 кг) 1/4',
          category: 'Подгузники',
          size: 'L',
        ),
      ),
      ['Размер L', '9–13 кг'],
    );
    expect(
      ProductAttributes.of(
        _p('S26 Подгузники детские "YokoSun" (до 6 кг)1/8', size: 'S'),
      ),
      ['Размер S', 'до 6 кг'],
    );
    expect(
      ProductAttributes.of(
        _p('M56 PR Трусики детские "YokoSun" Premium (6-10 кг) 1/4', size: 'M'),
      ),
      ['Размер M', '6–10 кг'],
    );
  });

  test('household goods: no «Размер M», consumer pack, not the box', () {
    expect(
      ProductAttributes.of(
        _p(
          'Таблетки для посудомоечной машины YokoSun, бесфосфатные, 100 шт. '
          '(6 шт./кор)',
          category: 'Таблетки и соль для посудомоечной машины',
          size: 'M',
        ),
      ),
      ['100 шт.'],
    );
    expect(
      ProductAttributes.of(
        _p('Гель для стирки YokoSun, Цветущий крокус,  2,1 л (8 шт./кор)'),
      ),
      ['2,1 л'],
    );
    expect(
      ProductAttributes.of(
        _p('Гель для мытья посуды YokoSun, Спелый арбуз, 5л (5 шт./кор.)'),
      ),
      ['5 л'],
    );
    expect(ProductAttributes.of(_p('Гель для стирки YokoSun')), isEmpty);
  });
}
