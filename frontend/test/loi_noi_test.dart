// Lời app nói về thứ vừa chụp phải đúng cho mọi ảnh, không riêng trang sách
// (Sáng thử app 01/01/2027: chụp cảnh vật mà app vẫn nói "trang").
import 'package:flutter_test/flutter_test.dart';
import 'package:tnp_vision/strings.dart';

void main() {
  test('lời nói và chữ về ảnh vừa chụp không gọi là "trang"', () {
    for (final cau in [
      S.greeting,
      S.working,
      S.stillWorking,
      S.retakeHint,
      S.unreadableHint,
      S.nothingToRepeat,
      S.captureSay,
      S.resultSay,
      S.busySay,
      S.newPageHint,
      S.resultTitle,
      S.repeatSay,
      S.detailSay,
      S.askSay,
      S.stateSending,
      S.askTitle,
      S.askOpen,
      S.askOpenNoStt,
      S.askNeedPage,
      S.askCannot,
      S.askEmptyShown,
      S.cmdHelp,
      ...S.askSuggestions,
    ]) {
      expect(cau.toLowerCase(), isNot(matches(RegExp(r'(^|\s)trang(\s|[.,…]|$)'))), reason: cau);
    }
  });

  test('ảnh máy chủ chưa phân loại được thì không hiện "Chữ và hình"', () {
    expect(S.capturedKindName('mixed'), isNull);
    expect(S.capturedKindName('table'), 'Bảng');
    expect(S.kindName('mixed'), 'Chữ và hình', reason: 'sách trong thư viện vẫn dùng');
  });
}
