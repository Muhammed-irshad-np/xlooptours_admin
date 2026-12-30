import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/constants/nationalities.dart';
import 'package:xloop_invoice/features/employee/domain/required_employee_details.dart';

void main() {
  final date = DateTime(2027);

  List<String> missing({
    bool isExternal = false,
    String position = 'Driver',
    String gender = 'Male',
    String nationality = 'Indian',
    bool joined = true,
    String idType = 'Iqama',
    String idNumber = '',
    String iqama = '',
    String bahrainId = '',
    String passport = 'P1',
  }) => missingEmployeeDetails(
    isExternal: isExternal,
    position: position,
    gender: gender,
    nationality: nationality,
    joinDate: joined ? date : null,
    idType: idType,
    idNumber: idNumber,
    iqamaNumber: iqama,
    iqamaExpiry: iqama.isEmpty ? null : date,
    bahrainResidenceNumber: bahrainId,
    bahrainResidenceExpiry: bahrainId.isEmpty ? null : date,
    passportNumber: passport,
    passportExpiry: passport.isEmpty ? null : date,
  );

  test('an empty form lists everything that is known to be needed', () {
    expect(
      missing(
        position: '',
        gender: '',
        nationality: '',
        joined: false,
        passport: '',
      ),
      [
        'Position',
        'Gender',
        'Nationality',
        'Join Date',
        'Passport No.',
        'Passport Expiry',
      ],
    );
  });

  test('other nationalities need an Iqama or a Bahrain residence ID', () {
    expect(missing(), ['Iqama Number', 'Iqama Expiry']);
    expect(missing(iqama: '2000000000'), isEmpty);
    expect(missing(bahrainId: '900000000'), isEmpty);
  });

  test('the Iqama is marked until something else replaces it', () {
    bool needed(String nationality, {String bahrainId = '', DateTime? expiry}) =>
        needsIqama(
          nationality: nationality,
          bahrainResidenceNumber: bahrainId,
          bahrainResidenceExpiry: expiry,
        );
    expect(needed(''), isTrue);
    expect(needed('Indian'), isTrue);
    expect(needed('Saudi'), isFalse);
    expect(needed('Indian', bahrainId: '900000000'), isTrue);
    expect(needed('Indian', bahrainId: '900000000', expiry: date), isFalse);
  });

  test('GCC nationals need a national ID and no Iqama', () {
    for (final nationality in ['Saudi', 'Bahraini', 'Omani']) {
      expect(kNationalities, contains(nationality));
      expect(missing(nationality: nationality), ['National ID']);
      expect(
        missing(
          nationality: nationality,
          idType: 'National ID',
          idNumber: '1000000000',
        ),
        isEmpty,
      );
    }
  });

  test('external staff only need position, gender and nationality', () {
    expect(
      missing(isExternal: true, joined: false, passport: ''),
      isEmpty,
    );
    expect(missing(isExternal: true, gender: ''), ['Gender']);
  });
}
