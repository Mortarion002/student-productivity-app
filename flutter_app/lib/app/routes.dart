/// Route paths. Features navigate only through these helpers.
class Routes {
  static const home = '/home';
  static const planner = '/planner';
  static const notes = '/notes';
  static const money = '/money';

  static const newTask = '/task/new';
  static String task(String id) => '/task/$id';

  static const newNote = '/note/new';
  static String note(String id) => '/note/$id';
  static String editNote(String id) => '/note/$id/edit';

  static const newExpense = '/expense/new';
  static String expense(String id) => '/expense/$id';

  static const insights = '/insights';
  static const settings = '/settings';
  static const help = '/settings/help';
  static const about = '/settings/about';

  static const tabRoots = [home, planner, notes, money];
}
