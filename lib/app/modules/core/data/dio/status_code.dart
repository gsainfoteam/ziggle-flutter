import 'package:dio/dio.dart';

extension StatusCodeX on Object {
  int? get statusCode => switch (this) {
    DioException(:final response) => response?.statusCode,
    _ => null,
  };
}
