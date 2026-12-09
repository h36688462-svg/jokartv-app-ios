import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/iptv_models.dart';
import 'tmdb_service.dart';

class StorageService {
  static const String keyActivationCode = 'activation_code';
  static const String keyFavorites = 'favorites_list';
  static const String keyAccounts = 'saved_accounts';
  static const String keyPin = 'parental_pin';
  static const String keyLockedCategories = 'locked_categories';

  static SharedPreferences? _prefs;

  static Future<SharedPreferences> get prefs async {
    if (_prefs == null) {
      _prefs = await SharedPreferences.getInstance();
    }
    return _prefs!;
  }

  static Future<void> purgeLegacyData() async {
    // No-op to preserve active session
  }

  // Active Account / Code
  static Future<String?> getActivationCode() async {
    final p = await prefs;
    return p.getString(keyActivationCode);
  }

  static Future<void> saveActivationCode(String code) async {
    final p = await prefs;
    await p.setString(keyActivationCode, code);
  }

  static Future<void> removeActivationCode() async {
    final p = await prefs;
    await p.remove(keyActivationCode);
  }

  // Stream Caching for Offline / Instant Load
  static Future<void> saveCachedStreams(String accountId, String type, List<StreamItem> streams) async {
    final p = await prefs;
    final jsonStr = json.encode(streams.map((e) => e.toJson()).toList());
    await p.setString('cache_streams_${accountId}_$type', jsonStr);
  }

  static Future<List<StreamItem>> getCachedStreams(String accountId, String type) async {
    final p = await prefs;
    final jsonStr = p.getString('cache_streams_${accountId}_$type');
    if (jsonStr == null || jsonStr.isEmpty) return [];
    try {
      final List<dynamic> decoded = json.decode(jsonStr) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((e) => StreamItem.fromJson(e, type))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // Favorites
  static Future<List<String>> getFavorites() async {
    final p = await prefs;
    return p.getStringList(keyFavorites) ?? [];
  }

  static Future<bool> isFavorite(String streamId) async {
    final list = await getFavorites();
    return list.contains(streamId);
  }

  static Future<void> toggleFavorite(String streamId) async {
    final p = await prefs;
    final list = await getFavorites();
    if (list.contains(streamId)) {
      list.remove(streamId);
    } else {
      list.add(streamId);
    }
    await p.setStringList(keyFavorites, list);
  }

  // Watch Progress
  static Future<int> getProgress(String streamId) async {
    final p = await prefs;
    return p.getInt('progress_$streamId') ?? 0;
  }

  static Future<void> saveProgress(String streamId, int positionMs) async {
    final p = await prefs;
    await p.setInt('progress_$streamId', positionMs);
  }

  static Future<void> saveProgressWithDuration(String streamId, int positionMs, int durationMs) async {
    final p = await prefs;
    await p.setInt('progress_$streamId', positionMs);
    await p.setInt('duration_$streamId', durationMs);
    if (durationMs > 0 && positionMs >= durationMs * 0.9) {
      await p.remove('progress_$streamId');
      await p.remove('duration_$streamId');
    }
  }

  static Future<List<StreamItem>> getContinueWatching(String sectionType) async {
    final history = await getHistory();
    final p = await prefs;
    List<StreamItem> result = [];
    for (var item in history) {
      final st = (item.streamType).toLowerCase();
      if (sectionType == 'movies' && (st == 'series' || st == 'shows' || st == 'live')) continue;
      if ((sectionType == 'series' || sectionType == 'shows') && !(st == 'series' || st == 'shows')) continue;

      final pos = p.getInt('progress_${item.streamId}') ?? 0;
      final dur = p.getInt('duration_${item.streamId}') ?? 0;
      if (pos > 3000) {
        if (dur > 0 && pos >= dur * 0.9) {
          continue;
        }

        // Force TMDb poster lookup if streamIcon is missing or empty
        if (item.streamIcon == null || item.streamIcon!.isEmpty) {
          try {
            final tmdb = await TmdbService.fetchMetadata(item.name, item.streamType);
            final posterPath = tmdb?['poster_path']?.toString();
            if (posterPath != null && posterPath.isNotEmpty) {
              final resolvedIcon = TmdbService.getImageUrl(posterPath);
              item = StreamItem(
                streamId: item.streamId,
                name: item.name,
                streamIcon: resolvedIcon,
                streamType: item.streamType,
                containerExtension: item.containerExtension,
                plot: item.plot,
                genre: item.genre,
                cast: item.cast,
                releaseDate: item.releaseDate,
                director: item.director,
                duration: item.duration,
              );
            }
          } catch (_) {}
        }

        result.add(item);
      }
    }
    return result;
  }

  static Future<void> removeProgress(String streamId) async {
    final p = await prefs;
    await p.remove('progress_$streamId');
    await p.remove('duration_$streamId');
    List<StreamItem> history = await getHistory();
    history.removeWhere((i) => i.streamId == streamId);
    await p.setString(keyHistory, json.encode(history.map((e) => e.toJson()).toList()));
  }

  // Watch History
  static const String keyHistory = 'watch_history_items';

  static Future<List<StreamItem>> getHistory() async {
    final p = await prefs;
    final jsonStr = p.getString(keyHistory) ?? '[]';
    try {
      final List<dynamic> decoded = json.decode(jsonStr) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((e) => StreamItem.fromJson(e, e['streamType'] ?? 'movies'))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> addToHistory(StreamItem item) async {
    final p = await prefs;
    List<StreamItem> history = await getHistory();
    history.removeWhere((i) => i.streamId == item.streamId);
    history.insert(0, item);
    if (history.length > 20) {
      history = history.sublist(0, 20);
    }
    final encoded = json.encode(history.map((e) => e.toJson()).toList());
    await p.setString(keyHistory, encoded);
  }

  // Saved Accounts
  static Future<List<UserAccount>> getSavedAccounts() async {
    final p = await prefs;
    final jsonStr = p.getString(keyAccounts) ?? '[]';
    try {
      final List<dynamic> decoded = json.decode(jsonStr) as List<dynamic>;
      final accounts = decoded
          .whereType<Map<String, dynamic>>()
          .map((e) => UserAccount.fromJson(e))
          .toList();
      return accounts;
    } catch (_) {
      return [];
    }
  }

  static Future<void> addAccount(UserAccount account) async {
    final accounts = await getSavedAccounts();
    if (!accounts.any((acc) => acc.username == account.username && acc.url == account.url)) {
      accounts.add(account);
      final p = await prefs;
      await p.setString(keyAccounts, json.encode(accounts.map((e) => e.toJson()).toList()));
    }
  }

  static Future<void> removeAccount(String accountId) async {
    final accounts = await getSavedAccounts();
    accounts.removeWhere((acc) => acc.id == accountId);
    final p = await prefs;
    await p.setString(keyAccounts, json.encode(accounts.map((e) => e.toJson()).toList()));
  }

  // Parental Control
  static Future<String> getPin() async {
    final p = await prefs;
    return p.getString(keyPin) ?? '0000';
  }

  static Future<void> setPin(String newPin) async {
    final p = await prefs;
    await p.setString(keyPin, newPin);
  }

  static Future<List<String>> getLockedCategories() async {
    final p = await prefs;
    return p.getStringList(keyLockedCategories) ?? [];
  }

  static Future<bool> isCategoryLocked(String categoryName) async {
    final list = await getLockedCategories();
    return list.contains(categoryName);
  }

  static Future<void> toggleCategoryLock(String categoryName) async {
    final p = await prefs;
    final list = await getLockedCategories();
    if (list.contains(categoryName)) {
      list.remove(categoryName);
    } else {
      list.add(categoryName);
    }
    await p.setStringList(keyLockedCategories, list);
  }

  // Watched Episodes for Series
  static Future<List<String>> getWatchedEpisodes(String seriesId) async {
    final p = await prefs;
    return p.getStringList('watched_series_$seriesId') ?? [];
  }

  static Future<void> toggleWatchedEpisode(String seriesId, String episodeId) async {
    final p = await prefs;
    final list = await getWatchedEpisodes(seriesId);
    if (!list.contains(episodeId)) {
      list.add(episodeId);
      await p.setStringList('watched_series_$seriesId', list);
    }
  }
}
