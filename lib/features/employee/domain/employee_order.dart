import 'entities/employee_entity.dart';

/// Orders employees by name, A to Z whatever the case. The database sorts
/// every small letter after all the capitals, which put "aaron" below "Zaid".
int compareEmployeesByName(EmployeeEntity a, EmployeeEntity b) => a.fullName
    .trim()
    .toLowerCase()
    .compareTo(b.fullName.trim().toLowerCase());
