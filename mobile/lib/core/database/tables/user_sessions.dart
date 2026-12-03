import 'package:drift/drift.dart';

import 'branches.dart';
import 'users.dart';

class UserSessions extends Table {
  TextColumn get id => text()();

  TextColumn get userId =>
      text().references(Users, #id, onDelete: KeyAction.cascade)();

  TextColumn get activeBranchId => text().nullable().references(
    Branches,
    #id,
    onDelete: KeyAction.setNull,
  )();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
