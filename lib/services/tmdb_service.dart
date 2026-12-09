import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class TmdbService {
  static const String apiKey = 'ae616ebe1210c288be780354f6c0d3f9';
  static final Map<String, Map<String, dynamic>> _memoryCache = {};

  /// Normalize Arabic characters: unify (أ, إ, آ -> ا), (ة -> ه), (ى -> ي), remove diacritics
  static String normalizeArabic(String input) {
    String text = input;
    text = text.replaceAll(RegExp(r'[\u064B-\u0652]'), '');
    text = text.replaceAll(RegExp(r'[أإآٱ]'), 'ا');
    text = text.replaceAll('ة', 'ه');
    text = text.replaceAll('ى', 'ي');
    return text.toLowerCase().trim();
  }

  /// Advanced title cleaning and candidate extraction for TMDb matching
  static List<Map<String, String>> generateTitleCandidates(String rawName) {
    final yearMatch = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(rawName);
    final year = yearMatch != null ? yearMatch.group(0)! : '';

    String cleaned = rawName
        .replaceAll(RegExp(r'^(AR|EN|TR|FR|ES|RU)\s*[:|\-]\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b(4K|UHD|1080p|720p|FHD|HD|WEB-DL|BluRay|CAM|HDRip|HEVC|H264|H265|HDR|REMUX|DV)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b(مترجم|مدبلج|حصري|كامل|جودة عالية|قصة عشق|برستيج)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b(S\d{1,2}E\d{1,2}|Season\s*\d+|Episode\s*\d+|الموسم\s*\d+|الحلقة\s*\d+)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[.*?\]|\(.*?\)|\{.*?\}', caseSensitive: false), '')
        .trim();

    if (year.isNotEmpty) {
      cleaned = cleaned.replaceAll(year, '').trim();
    }

    final parts = cleaned.split(RegExp(r'[-–—|/]+'));
    List<Map<String, String>> candidates = [];

    for (var part in parts) {
      final cand = normalizeArabic(part);
      if (cand.isNotEmpty && cand.length > 1) {
        candidates.add({'cleanTitle': cand, 'year': year});
      }
    }

    final fullCand = normalizeArabic(cleaned);
    if (fullCand.isNotEmpty && !candidates.any((c) => c['cleanTitle'] == fullCand)) {
      candidates.insert(0, {'cleanTitle': fullCand, 'year': year});
    }

    return candidates;
  }

  /// Search Movie or TV on TMDB with multi-candidate search fallback & local caching
  static Future<Map<String, dynamic>?> fetchMetadata(String rawTitle, String type) async {
    if (rawTitle.isEmpty) return null;
    if (_memoryCache.containsKey(rawTitle)) {
      return _memoryCache[rawTitle];
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString('tmdb_$rawTitle');
      if (cachedJson != null) {
        final decoded = json.decode(cachedJson) as Map<String, dynamic>;
        _memoryCache[rawTitle] = decoded;
        return decoded;
      }
    } catch (_) {}

    try {
      final candidates = generateTitleCandidates(rawTitle);
      if (candidates.isEmpty) return null;

      final endpoint = (type == 'series' || type == 'tv' || type == 'shows') ? 'tv' : 'movie';
      Map<String, dynamic>? result;

      for (var cand in candidates) {
        final query = cand['cleanTitle'] ?? '';
        final year = cand['year'] ?? '';

        if (query.isEmpty) continue;

        result = await _executeSearch(endpoint, query, year.isNotEmpty ? year : null);
        if (result != null && result['poster_path'] != null) break;

        result = await _executeSearch(endpoint, query, null);
        if (result != null && result['poster_path'] != null) break;
      }

      if (result == null || result['poster_path'] == null) {
        for (var cand in candidates) {
          final query = cand['cleanTitle'] ?? '';
          if (query.isNotEmpty) {
            result = await _executeMultiSearch(query);
            if (result != null && result['poster_path'] != null) break;
          }
        }
      }

      if (result != null) {
        _memoryCache[rawTitle] = result;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('tmdb_$rawTitle', json.encode(result));
        } catch (_) {}
      }

      return result;
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> _executeSearch(String endpoint, String query, String? year) async {
    try {
      var url = 'https://api.themoviedb.org/3/search/$endpoint?api_key=$apiKey&query=${Uri.encodeComponent(query)}';
      if (year != null && year.isNotEmpty) {
        url += '&year=$year';
      }

      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final results = data['results'] as List?;
        if (results != null && results.isNotEmpty) {
          final id = results.first['id'];
          return await fetchDetails(endpoint, id);
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> _executeMultiSearch(String query) async {
    try {
      final url = 'https://api.themoviedb.org/3/search/multi?api_key=$apiKey&query=${Uri.encodeComponent(query)}';
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final results = data['results'] as List?;
        if (results != null && results.isNotEmpty) {
          final first = results.first;
          final mediaType = first['media_type'];
          final id = first['id'];
          if (mediaType == 'movie' || mediaType == 'tv') {
            return await fetchDetails(mediaType, id);
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> fetchDetails(String endpoint, int id) async {
    try {
      final url = 'https://api.themoviedb.org/3/$endpoint/$id?api_key=$apiKey&append_to_response=credits,videos,images,recommendations&language=ar-SA';
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  static String getImageUrl(String? path, {String size = 'w500'}) {
    if (path == null || path.isEmpty) return '';
    return 'https://image.tmdb.org/t/p/$size$path';
  }

  static String? getYouTubeTrailerUrl(Map<String, dynamic>? details) {
    if (details == null) return null;
    final videos = details['videos']?['results'] as List?;
    if (videos == null || videos.isEmpty) return null;

    final trailer = videos.firstWhere(
      (v) => v['site'] == 'YouTube' && (v['type'] == 'Trailer' || v['type'] == 'Teaser'),
      orElse: () => videos.first,
    );

    final key = trailer?['key'];
    if (key != null) {
      return 'https://www.youtube.com/watch?v=$key';
    }
    return null;
  }

  static String? getClearLogo(Map<String, dynamic>? details) {
    if (details == null) return null;
    final logos = details['images']?['logos'] as List?;
    if (logos == null || logos.isEmpty) return null;

    final logoPath = logos.first['file_path']?.toString();
    if (logoPath != null) {
      return getImageUrl(logoPath, size: 'w500');
    }
    return null;
  }
}
