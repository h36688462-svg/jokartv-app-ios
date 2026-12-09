import '../models/iptv_models.dart';
import 'iptv_api_client.dart';

class IptvCatalogPreloader {
  static final Map<String, List<CategoryItem>> _cachedCategories = {};
  static final Map<String, List<StreamItem>> _cachedStreams = {};
  static final Set<String> _loadingTypes = {};

  static bool isLoaded(String streamType) {
    return _cachedStreams.containsKey(streamType) && (_cachedStreams[streamType]?.isNotEmpty ?? false);
  }

  static List<CategoryItem> getCategories(String streamType) {
    return _cachedCategories[streamType] ?? [];
  }

  static List<StreamItem> getStreams(String streamType) {
    return _cachedStreams[streamType] ?? [];
  }

  static Future<void> preloadAll(String activeCode) async {
    if (activeCode.isEmpty) return;
    for (var type in ['live', 'movies', 'series']) {
      if (!isLoaded(type) && !_loadingTypes.contains(type)) {
        _loadingTypes.add(type);
        try {
          String action;
          if (type == 'live') {
            action = 'get_live_categories';
          } else if (type == 'movies') {
            action = 'get_vod_categories';
          } else {
            action = 'get_series_categories';
          }

          final cats = await IptvApiClient.getCategories(activeCode, action);
          final streams = await IptvApiClient.getStreams(activeCode, type, '');

          _cachedCategories[type] = cats;
          _cachedStreams[type] = streams;
        } catch (_) {} finally {
          _loadingTypes.remove(type);
        }
      }
    }
  }

  static void clear() {
    _cachedCategories.clear();
    _cachedStreams.clear();
    _loadingTypes.clear();
  }
}
