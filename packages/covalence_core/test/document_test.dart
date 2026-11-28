import 'package:covalence_core/covalence_core.dart';
import 'package:test/test.dart';

void main() {
  final text = TextItem(const [TextRun('DMF')], position: const Point2(0, 0));

  test(
    'keeps itself for its own molecule, so unchanged edits stay identical',
    () {
      final document = Document();
      expect(
        identical(document.withMolecule(document.molecule), document),
        isTrue,
      );
      expect(identical(document.withMolecule(Molecule()), document), isFalse);
    },
  );

  test('never reuses the id of a removed text', () {
    final (withText, id) = Document().addText(text);
    final (_, next) = withText.removeText(id).addText(text);
    expect(next, id + 1);
  });

  test('keeps text ids when the molecule changes', () {
    final (withText, id) = Document().addText(text);
    final (_, next) = withText.withMolecule(Molecule()).addText(text);
    expect(next, id + 1);
  });

  test('rejects replacing or removing a missing text', () {
    expect(() => Document().replaceText(0, text), throwsArgumentError);
    expect(() => Document().removeText(0), throwsArgumentError);
  });
}
