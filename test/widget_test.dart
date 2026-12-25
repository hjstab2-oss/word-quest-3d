import 'package:flutter_test/flutter_test.dart';
import 'package:word_quest_3d/data/models/vocab_models.dart';

void main() {
  test('VocabPack parses schema cleanly', () {
    final pack = VocabPack.fromJson({
      'pack_id': 'test_pack',
      'title': 'حزمة اختبار',
      'age_mode': 'early_kids',
      'units': [
        {
          'unit_id': 'u1',
          'order': 1,
          'title': 'الوحدة 1',
          'words': [
            {
              'id': 'w1',
              'en': 'Cat',
              'ar': 'قطة',
              'tts_text': 'Cat',
              'visual': '🐱',
            },
          ],
        },
      ],
    });

    expect(pack.ageMode, AgeMode.earlyKids);
    expect(pack.totalWords, 1);
    expect(pack.allWords.first.cleanEn, 'Cat');
  });
}
