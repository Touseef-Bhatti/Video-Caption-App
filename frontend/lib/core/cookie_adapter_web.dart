import 'package:dio/dio.dart';
import 'package:dio/browser.dart';

void enableCookieSessions(Dio dio) {
  dio.httpClientAdapter = BrowserHttpClientAdapter(withCredentials: true);
}
