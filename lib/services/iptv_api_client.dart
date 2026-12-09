import 'dart:convert';
import 'dart:io' show Platform, SocketException;
import 'dart:async' show TimeoutException;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/iptv_models.dart';

class UrlHelper {
  static String normalize(String? rawUrl, {String? activeHost}) {
    if (rawUrl == null || rawUrl.isEmpty) return '';
    String u = rawUrl.trim();

    if (u.startsWith('//')) {
      u = 'http:$u';
    } else if (u.startsWith('/') && activeHost != null && activeHost.isNotEmpty) {
      String base = activeHost.trim();
      if (base.endsWith('/')) base = base.substring(0, base.length - 1);
      if (!base.startsWith('http://') && !base.startsWith('https://')) {
        base = 'http://$base';
      }
      u = '$base$u';
    }

    final uri = Uri.tryParse(u);
    if (uri != null && uri.hasScheme && (uri.scheme == 'http' || uri.scheme == 'https' || uri.scheme == 'rtmp' || uri.scheme == 'rtsp') && uri.host.isNotEmpty) {
      return u;
    }
    return u;
  }

  static bool isValid(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return false;
    if (rawUrl.startsWith('data:')) return true;
    final uri = Uri.tryParse(rawUrl.trim());
    return uri != null && uri.hasScheme && (uri.scheme == 'http' || uri.scheme == 'https' || uri.scheme == 'rtmp' || uri.scheme == 'rtsp') && uri.host.isNotEmpty;
  }
}

class IptvApiClient {
  static const String defaultHost = ''; // Zero embedded server URLs
  static String? _activeServerUrl;
  static String? _activeUsername;
  static String? _activePassword;

  static const Map<String, String> defaultHeaders = {
    'User-Agent': 'VLC/3.0.16 LibVLC/3.0.16',
    'Accept': '*/*',
  };

  static String cleanServerUrl(String rawUrl) {
    var url = rawUrl.trim();
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    return url;
  }

  static Future<void> setActiveCredentials(String serverUrl, String username, String password) async {
    _activeServerUrl = cleanServerUrl(serverUrl);
    _activeUsername = username;
    _activePassword = password;
    clearCache();
  }

  static void _ensureCredentials(String code) {
    if (code.contains('|')) {
      final parts = code.split('|');
      if (parts.length >= 3) {
        _activeServerUrl = cleanServerUrl(parts[0].trim());
        _activeUsername = parts[1].trim();
        _activePassword = parts[2].trim();
      }
    } else if (isM3u(code)) {
      _activeServerUrl = cleanServerUrl(code);
    }
  }

  // Isolated caches per profile and section
  static final Map<String, List<CategoryItem>> _categoriesCache = {};
  static final Map<String, List<StreamItem>> _streamsCache = {};

  static void clearCache() {
    _categoriesCache.clear();
    _streamsCache.clear();
    _activeServerUrl = null;
    _activeUsername = null;
    _activePassword = null;
  }

  static bool isM3u(String code) {
    final c = code.trim();
    return ((c.startsWith('http://') || c.startsWith('https://')) && (c.contains('.m3u') || c.contains('.m3u8') || c.contains('get.php'))) || c.startsWith('data:');
  }

  static String _sanitizeM3uGroup(String? rawGroup, String streamType) {
    final cleaned = (rawGroup ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isNotEmpty) return cleaned;
    switch (streamType) {
      case 'live':
        return 'Live Channels';
      case 'movies':
        return 'Movies';
      case 'series':
        return 'Series';
      default:
        return 'General';
    }
  }

  static String _detectM3uStreamType({
    required String title,
    required String group,
    required String url,
  }) {
    final t = title.toLowerCase();
    final g = group.toLowerCase();
    final u = url.toLowerCase();

    final isSeries = u.contains('/series/') ||
        g.contains('series') ||
        g.contains('shows') ||
        g.contains('مسلسلات') ||
        RegExp(r'\bs\d{1,2}\s*e\d{1,2}\b|\bseason\b|\bالحلقة\b|\bموسم\b').hasMatch(t);
    if (isSeries) return 'series';

    final isMovie = u.contains('/movie/') ||
        u.contains('/vod/') ||
        u.endsWith('.mp4') ||
        u.endsWith('.mkv') ||
        u.endsWith('.avi') ||
        u.endsWith('.m4v') ||
        g.contains('movie') ||
        g.contains('vod') ||
        g.contains('أفلام') ||
        g.contains('افلام');
    if (isMovie) return 'movies';

    return 'live';
  }

  static Future<Map<String, dynamic>?> verifyServerLogin(String host, String username, String password) async {
    final cleanedServer = cleanServerUrl(host);
    await setActiveCredentials(cleanedServer, username, password);

    try {
      final url = Uri.parse('$cleanedServer/player_api.php?username=$username&password=$password');
      final response = await http.get(url, headers: defaultHeaders).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is Map<String, dynamic>) {
          final userInfo = decoded['user_info'];
          if (userInfo != null && userInfo is Map<String, dynamic>) {
            final auth = userInfo['auth'];
            final status = userInfo['status'];
            if (auth == 0 || status == 'Expired' || status == 'Disabled') {
              throw Exception('Account is expired, disabled, or invalid credentials.');
            }
            return decoded;
          }
          return decoded;
        } else if (decoded is List) {
          return {'user_info': {'username': username, 'auth': 1}};
        }
        throw Exception('Invalid server response format.');
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        throw Exception('Unauthorized access (HTTP ${response.statusCode}). Please check credentials.');
      } else if (response.statusCode == 404) {
        throw Exception('Server URL not found (HTTP 404). Please verify the server address.');
      } else {
        throw Exception('Server error (HTTP ${response.statusCode}).');
      }
    } on TimeoutException {
      throw Exception('Connection timed out. Please check your network connection and server URL.');
    } on SocketException {
      throw Exception('Could not reach the server. Please check your internet connection.');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Connection failed. Please check your server URL and network.');
    }
  }

  static Future<bool> verifyM3uUrl(String m3uUrl) async {
    try {
      String u = UrlHelper.normalize(m3uUrl);
      if (u.startsWith('data:')) {
        return true;
      }
      if (!UrlHelper.isValid(u)) {
        throw Exception('Invalid M3U playlist URL.');
      }
      final response = await http.get(Uri.parse(u), headers: defaultHeaders).timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) {
        final body = utf8.decode(response.bodyBytes);
        if (body.contains('#EXTINF') || body.contains('http://') || body.contains('https://')) {
          return true;
        }
        throw Exception('Invalid or empty M3U playlist format.');
      } else {
        throw Exception('Failed to load M3U playlist (HTTP ${response.statusCode}).');
      }
    } on TimeoutException {
      throw Exception('Connection timed out while loading M3U playlist.');
    } on SocketException {
      throw Exception('Could not connect to M3U URL. Please check your internet.');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Could not reach M3U URL. Please verify the link.');
    }
  }

  static Future<Map<String, dynamic>?> verifyActivationCode(String code, {String? host}) async {
    if (isM3u(code)) {
      return {'user_info': {'username': 'M3U User', 'auth': 1}};
    }
    return null;
  }

  static Future<List<CategoryItem>> getCategories(
    String code,
    String action, {
    String? host,
    String? username,
    String? password,
    bool useCache = true,
  }) async {
    _ensureCredentials(code);

    if (isM3u(code)) {
      String mediaType = 'movies';
      if (action.contains('live')) mediaType = 'live';
      if (action.contains('series') || action.contains('shows')) mediaType = 'series';

      final cacheKey = 'm3u_cats_${code.hashCode}_$mediaType';
      if (useCache && _categoriesCache.containsKey(cacheKey)) {
        return _categoriesCache[cacheKey]!;
      }

      final allM3u = await parseM3uPlaylist(code, mediaType);
      final typeStreams = allM3u.where((s) => s.streamType == mediaType).toList();

      final Map<String, CategoryItem> groupedMap = {};
      for (final s in typeStreams) {
        final g = (s.categoryId ?? '').trim();
        if (g.isNotEmpty && !groupedMap.containsKey(g.toLowerCase())) {
          groupedMap[g.toLowerCase()] = CategoryItem(categoryId: g, categoryName: g);
        }
      }

      final List<CategoryItem> catList = [
        CategoryItem(categoryId: 'all', categoryName: 'All'),
        ...groupedMap.values,
      ];

      _categoriesCache[cacheKey] = catList;
      return catList;
    }

    String h = _activeServerUrl ?? cleanServerUrl(host ?? defaultHost);
    String user = username ?? _activeUsername ?? code;
    String pass = password ?? _activePassword ?? code;

    if (code.contains('|')) {
      final parts = code.split('|');
      if (parts.length >= 3) {
        h = cleanServerUrl(parts[0].trim());
        user = parts[1].trim();
        pass = parts[2].trim();
      }
    }

    if (h.endsWith('/')) {
      h = h.substring(0, h.length - 1);
    }

    final cacheKey = '$h-$action';
    if (useCache && _categoriesCache.containsKey(cacheKey)) {
      return _categoriesCache[cacheKey]!;
    }

    try {
      final url = Uri.parse('$h/player_api.php?username=$user&password=$pass&action=$action');
      final response = await http.get(url, headers: defaultHeaders).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        final categories = parseCategoriesDynamic(decoded);
        if (categories.isNotEmpty) {
          _categoriesCache[cacheKey] = categories;
          return categories;
        }
      }
    } catch (e) {
      debugPrint('getCategories error: $e');
    }
    return [];
  }

  static List<CategoryItem> parseCategoriesDynamic(dynamic decoded) {
    if (decoded is List) {
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((e) => CategoryItem.fromJson(e))
          .toList();
    } else if (decoded is Map<String, dynamic>) {
      for (var key in ['categories', 'data', 'result', 'channels', 'vod', 'series']) {
        if (decoded[key] is List) {
          return (decoded[key] as List)
              .whereType<Map<String, dynamic>>()
              .map((e) => CategoryItem.fromJson(e))
              .toList();
        }
      }
      for (var val in decoded.values) {
        if (val is List) {
          return val
              .whereType<Map<String, dynamic>>()
              .map((e) => CategoryItem.fromJson(e))
              .toList();
        }
      }
    }
    return [];
  }

  static Future<List<StreamItem>> getStreams(
    String code,
    String type,
    String categoryId, {
    String? host,
    String? username,
    String? password,
    bool useCache = true,
  }) async {
    _ensureCredentials(code);

    if (isM3u(code)) {
      final cacheKey = 'm3u_streams_${code.hashCode}_${type}_${categoryId.trim().toLowerCase()}';
      if (useCache && _streamsCache.containsKey(cacheKey)) {
        return _streamsCache[cacheKey]!;
      }

      final allM3u = await parseM3uPlaylist(code, type);
      final typeFiltered = allM3u.where((s) => s.streamType == type).toList();

      final selectedCat = categoryId.trim();
      final List<StreamItem> result;
      if (selectedCat.isEmpty || selectedCat.toLowerCase() == 'all' || selectedCat.toLowerCase() == 'favorites') {
        result = typeFiltered;
      } else {
        result = typeFiltered
            .where((s) => (s.categoryId ?? '').trim().toLowerCase() == selectedCat.toLowerCase())
            .toList();
      }

      _streamsCache[cacheKey] = result;
      return result;
    }

    String h = _activeServerUrl ?? cleanServerUrl(host ?? defaultHost);
    String user = username ?? _activeUsername ?? code;
    String pass = password ?? _activePassword ?? code;

    if (code.contains('|')) {
      final parts = code.split('|');
      if (parts.length >= 3) {
        h = cleanServerUrl(parts[0].trim());
        user = parts[1].trim();
        pass = parts[2].trim();
      }
    }

    if (h.endsWith('/')) {
      h = h.substring(0, h.length - 1);
    }

    final cacheKey = '$h-$type-$categoryId';
    if (useCache && _streamsCache.containsKey(cacheKey)) {
      return _streamsCache[cacheKey]!;
    }

    String action;
    switch (type) {
      case 'live':
        action = 'get_live_streams';
        break;
      case 'movies':
        action = 'get_vod_streams';
        break;
      case 'series':
      case 'shows':
        action = 'get_series';
        break;
      default:
        action = 'get_vod_streams';
    }

    var urlStr = '$h/player_api.php?username=$user&password=$pass&action=$action';
    if (categoryId.isNotEmpty && categoryId != 'favorites' && categoryId != 'all' && categoryId != 'live' && categoryId != 'movies' && categoryId != 'series') {
      urlStr += '&category_id=$categoryId';
    }

    try {
      final url = Uri.parse(urlStr);
      final response = await http.get(url, headers: defaultHeaders).timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        List<StreamItem> streams = [];

        if (decoded is List) {
          streams = decoded
              .whereType<Map<String, dynamic>>()
              .map((e) => StreamItem.fromJson(e, type, host: h))
              .toList();
        } else if (decoded is Map<String, dynamic>) {
          for (var key in ['streams', 'data', 'result', 'movies', 'series', 'payload', 'channels']) {
            if (decoded[key] is List) {
              streams = (decoded[key] as List)
                  .whereType<Map<String, dynamic>>()
                  .map((e) => StreamItem.fromJson(e, type, host: h))
                  .toList();
              break;
            }
          }
          if (streams.isEmpty) {
            for (var val in decoded.values) {
              if (val is List) {
                streams = val
                    .whereType<Map<String, dynamic>>()
                    .map((e) => StreamItem.fromJson(e, type, host: h))
                    .toList();
                break;
              }
            }
          }
        }

        _streamsCache[cacheKey] = streams;

        if (categoryId.isNotEmpty && categoryId != 'favorites' && categoryId != 'all' && categoryId != 'live' && categoryId != 'movies' && categoryId != 'series') {
          return streams.where((s) => (s.categoryId ?? '').toString().trim().toLowerCase() == categoryId.trim()).toList();
        }
        return streams;
      }
    } catch (e) {
      debugPrint('getStreams error: $e');
    }
    return [];
  }

  static Future<List<StreamItem>> parseM3uPlaylist(String m3uUrl, String type) async {
    try {
      String activeHost = '';
      if (m3uUrl.startsWith('data:')) {
        final commaIdx = m3uUrl.indexOf(',');
        if (commaIdx != -1) {
          final encoded = m3uUrl.substring(commaIdx + 1);
          final decodedBytes = utf8.encode(Uri.decodeComponent(encoded));
          return await compute(parseM3uBytes, {'bytes': decodedBytes, 'host': activeHost});
        }
      }

      String u = UrlHelper.normalize(m3uUrl);
      if (!UrlHelper.isValid(u)) return [];

      final uriObj = Uri.tryParse(u);
      if (uriObj != null && uriObj.host.isNotEmpty) {
        activeHost = '${uriObj.scheme}://${uriObj.authority}';
      }

      final response = await http.get(Uri.parse(u), headers: defaultHeaders).timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) {
        return await compute(parseM3uBytes, {'bytes': response.bodyBytes, 'host': activeHost});
      }
    } catch (_) {}
    return [];
  }

  static List<StreamItem> parseM3uBytes(Map<String, dynamic> params) {
    final bytes = params['bytes'] as List<int>;
    final host = params['host'] as String? ?? '';
    final lines = utf8.decode(bytes).split(RegExp(r'\r\n|\n'));
    List<StreamItem> streams = [];
    String? currentTitle;
    String? currentLogo;
    String? currentGroup;

    for (var line in lines) {
      line = line.trim();
      if (line.startsWith('#EXTINF:')) {
        final nameMatch = RegExp(r',(.+)$').firstMatch(line);
        if (nameMatch != null) {
          currentTitle = nameMatch.group(1)?.trim();
        }
        final logoMatch = RegExp(r'tvg-logo="([^"]*)"').firstMatch(line);
        if (logoMatch != null) {
          currentLogo = logoMatch.group(1);
        }
        final groupMatch = RegExp(r'group-title="([^"]*)"').firstMatch(line);
        if (groupMatch != null) {
          currentGroup = groupMatch.group(1);
        }
      } else if (line.isNotEmpty && !line.startsWith('#')) {
        final streamUrl = line;

        final streamType = _detectM3uStreamType(
          title: currentTitle ?? '',
          group: currentGroup ?? '',
          url: streamUrl,
        );
        final normalizedGroup = _sanitizeM3uGroup(currentGroup, streamType);
        final normalizedLogo = UrlHelper.normalize(currentLogo, activeHost: host);

        streams.add(StreamItem(
          streamId: streamUrl,
          name: (currentTitle != null && currentTitle.trim().isNotEmpty) ? currentTitle.trim() : 'Media Item',
          streamIcon: normalizedLogo.isNotEmpty ? normalizedLogo : null,
          categoryId: normalizedGroup,
          streamType: streamType,
        ));
        currentTitle = null;
        currentLogo = null;
        currentGroup = null;
      }
    }
    return streams;
  }

  static Future<SeriesDetails?> getSeriesInfo(String code, String seriesId, {String? host}) async {
    _ensureCredentials(code);
    if (isM3u(code)) return null;

    String h = _activeServerUrl ?? cleanServerUrl(host ?? defaultHost);
    String user = code;
    String pass = code;

    if (code.contains('|')) {
      final parts = code.split('|');
      if (parts.length >= 3) {
        h = cleanServerUrl(parts[0].trim());
        user = parts[1].trim();
        pass = parts[2].trim();
      }
    }

    try {
      final url = Uri.parse('$h/player_api.php?username=$user&password=$pass&action=get_series_info&series_id=$seriesId');
      final response = await http.get(url, headers: defaultHeaders).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is Map<String, dynamic>) {
          return SeriesDetails.fromJson(decoded);
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<VodDetails?> getVodInfo(String code, String vodId, {String? host}) async {
    _ensureCredentials(code);
    if (isM3u(code)) return null;

    String h = _activeServerUrl ?? cleanServerUrl(host ?? defaultHost);
    String user = code;
    String pass = code;

    if (code.contains('|')) {
      final parts = code.split('|');
      if (parts.length >= 3) {
        h = cleanServerUrl(parts[0].trim());
        user = parts[1].trim();
        pass = parts[2].trim();
      }
    }

    try {
      final url = Uri.parse('$h/player_api.php?username=$user&password=$pass&action=get_vod_info&vod_id=$vodId');
      final response = await http.get(url, headers: defaultHeaders).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is Map<String, dynamic>) {
          return VodDetails.fromJson(decoded);
        }
      }
    } catch (_) {}
    return null;
  }

  static String getStreamUrl(String code, String type, String streamId, {String? extension, String? host}) {
    _ensureCredentials(code);
    if (isM3u(code) || streamId.startsWith('http://') || streamId.startsWith('https://')) {
      return UrlHelper.normalize(streamId);
    }

    String h = _activeServerUrl ?? cleanServerUrl(host ?? defaultHost);
    String user = code;
    String pass = code;

    if (code.contains('|')) {
      final parts = code.split('|');
      if (parts.length >= 3) {
        h = cleanServerUrl(parts[0].trim());
        user = parts[1].trim();
        pass = parts[2].trim();
      }
    }

    final ext = (extension != null && extension.isNotEmpty) ? extension : 'mp4';
    switch (type) {
      case 'live':
        if (!kIsWeb && Platform.isIOS) {
          return '$h/live/$user/$pass/$streamId.m3u8';
        }
        return '$h/live/$user/$pass/$streamId.ts';
      case 'movies':
        return '$h/movie/$user/$pass/$streamId.$ext';
      case 'series':
        return '$h/series/$user/$pass/$streamId.$ext';
      default:
        if (!kIsWeb && Platform.isIOS) {
          return '$h/live/$user/$pass/$streamId.m3u8';
        }
        return '$h/live/$user/$pass/$streamId.ts';
    }
  }
}
