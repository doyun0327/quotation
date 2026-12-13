import 'package:flutter_test/flutter_test.dart';
import 'package:quotation/data/invite_deep_link.dart';

void main() {
  test('pulls the invite code out of pasted text', () {
    expect(InviteDeepLink.codeFromText('디어달링 초대 코드 abc234'), 'ABC234');
    expect(InviteDeepLink.codeFromText('Dearly 초대 코드 XYZ789 같이 해요'), 'XYZ789');
    expect(
      InviteDeepLink.codeFromText('https://dearly-cf730.web.app/invite/qwe123'),
      'QWE123',
    );
    expect(InviteDeepLink.codeFromText('  ABC234 '), 'ABC234');
    expect(InviteDeepLink.codeFromText('안녕하세요'), isNull);
    expect(InviteDeepLink.codeFromText(null), isNull);
  });
}
