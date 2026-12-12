import 'course.dart';

/// Course data: marks, distances, wind groups and courses for a club.
abstract interface class CourseRepository {
  Stream<List<Mark>> watchMarks(String clubId);
  Future<String> saveMark(Mark mark);
  Future<void> deleteMark(String markId);

  Future<List<MarkDistance>> getMarkDistances(String clubId);
  Future<void> saveMarkDistance(String clubId, MarkDistance distance);

  Stream<List<WindGroup>> watchWindGroups(String clubId);

  Stream<List<Course>> watchCourses(String clubId, {bool activeOnly = true});
  Future<Course?> getCourse(String courseId);
  Future<String> saveCourse(Course course);
  Future<void> deleteCourse(String courseId);
}
