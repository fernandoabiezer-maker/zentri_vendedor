import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:zentri_vendedor/services/api_dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class EscanerService {
  final Dio _dio = ApiDio.instance;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const String _tokenKey = 'escaner_caja_token';
  static const String _codigoKey = 'escaner_caja_codigo';

  Future<void> guardarSesion({required String token, required String codigo}) async {
    await _storage.write(key: _tokenKey, value: token);
    await _storage.write(key: _codigoKey, value: codigo);
  }

  Future<Map<String, String?>> leerSesion() async {
    return {
      'token': await _storage.read(key: _tokenKey),
      'codigo': await _storage.read(key: _codigoKey),
    };
  }

  Future<void> borrarSesion() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _codigoKey);
  }

  Future<Map<String, dynamic>> cerrarSesion(String token) async {
    try {
      final response = await _dio.post(
        '/api/escaner/cerrar',
        data: jsonEncode({'token': token}),
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      final body = response.data;
      final map = body is Map ? Map<String, dynamic>.from(body) : <String, dynamic>{};
      map['status'] = response.statusCode;
      return map;
    } catch (e) {
      return {'ok': false, 'mensaje': 'Error de conexión: $e', 'status': null};
    }
  }

  Future<Map<String, dynamic>> vincular(String codigo) async {
    try {
      final response = await _dio.post(
        '/api/escaner/vincular',
        data: jsonEncode({'codigo': codigo}),
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if ((response.statusCode ?? 0) >= 200 && (response.statusCode ?? 0) < 300) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      final body = response.data;
      return {
        'ok': false,
        'mensaje': body is Map ? (body['mensaje'] ?? 'Código inválido') : 'Código inválido',
      };
    } catch (e) {
      return {'ok': false, 'mensaje': 'Error de conexión: $e'};
    }
  }

  Future<Map<String, dynamic>> estadoSesion(String token) async {
    try {
      final response = await _dio.get(
        '/api/escaner/sesion',
        queryParameters: {'token': token},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      final body = response.data;
      final map = body is Map ? Map<String, dynamic>.from(body) : <String, dynamic>{};
      map['status'] = response.statusCode;
      return map;
    } catch (e) {
      return {'ok': false, 'mensaje': 'Error de conexión: $e', 'status': null};
    }
  }

  Future<Map<String, dynamic>> buscarProducto(String codigo) async {
    try {
      final response = await _dio.get(
        '/api/escaner/producto',
        queryParameters: {'codigo': codigo},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if ((response.statusCode ?? 0) >= 200 && (response.statusCode ?? 0) < 300) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      final body = response.data;
      return {
        'ok': false,
        'mensaje': body is Map ? (body['mensaje'] ?? 'Producto no encontrado') : 'Producto no encontrado',
      };
    } catch (e) {
      return {'ok': false, 'mensaje': 'Error de conexión: $e'};
    }
  }

  Future<Map<String, dynamic>> enviarCodigo({
    required String token,
    required String codigo,
  }) async {
    try {
      final response = await _dio.post(
        '/api/escaner/evento',
        data: jsonEncode({'token': token, 'codigo': codigo}),
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if ((response.statusCode ?? 0) >= 200 && (response.statusCode ?? 0) < 300) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      final body = response.data;
      return {
        'ok': false,
        'mensaje': body is Map ? (body['mensaje'] ?? 'No se pudo enviar el código') : 'No se pudo enviar el código',
        'status': response.statusCode,
      };
    } catch (e) {
      return {'ok': false, 'mensaje': 'Error de conexión: $e'};
    }
  }
}
