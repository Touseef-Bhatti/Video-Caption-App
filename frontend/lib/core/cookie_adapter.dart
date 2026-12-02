import 'package:dio/dio.dart';

import 'cookie_adapter_stub.dart'
    if (dart.library.js_interop) 'cookie_adapter_web.dart' as platform;

void enableCookieSessions(Dio dio) => platform.enableCookieSessions(dio);
