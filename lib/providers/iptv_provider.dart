import 'package:flutter/material.dart';
import '../models/iptv_models.dart';
import '../services/iptv_api_client.dart';
import '../services/storage_service.dart';

class IptvProvider extends ChangeNotifier {
  String _currentTab = 'movies';
  bool _isLoading = false;
  String? _error;
  List<DashboardCategory> _dashboardCategories = [];
  List<StreamItem> _categoryStreams = [];
  List<String> _favoriteIds = [];

  String get currentTab => _currentTab;
  bool get isLoading => _isLoading;
  String? get error => _error;
  List<DashboardCategory> get dashboardCategories => _dashboardCategories;
  List<StreamItem> get categoryStreams => _categoryStreams;
  List<String> get favoriteIds => _favoriteIds;

  void setTab(String tab, String code) {
    if (_currentTab != tab) {
      _currentTab = tab;
      loadData(code);
    }
  }

  Future<void> loadFavorites() async {
    _favoriteIds = await StorageService.getFavorites();
    notifyListeners();
  }

  Future<void> loadData(String code) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    await loadFavorites();

    try {
      if (_currentTab == 'favorites') {
        await _loadFavoritesData(code);
      } else {
        await _loadCategoryData(code, _currentTab);
      }
    } catch (e) {
      _error = 'Failed to load content: ${e.toString().replaceAll('Exception: ', '')}';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> _loadCategoryData(String code, String tab) async {
    String categoryAction;
    switch (tab) {
      case 'movies':
        categoryAction = 'get_vod_categories';
        break;
      case 'series':
      case 'shows':
        categoryAction = 'get_series_categories';
        break;
      case 'live':
        categoryAction = 'get_live_categories';
        break;
      default:
        categoryAction = 'get_vod_categories';
    }

    List<CategoryItem> categories = [];
    List<StreamItem> allStreams = [];

    try {
      categories = await IptvApiClient.getCategories(code, categoryAction);
    } catch (_) {}

    try {
      allStreams = await IptvApiClient.getStreams(code, tab, '');
    } catch (_) {}

    // Strict type filtering per tab
    final filteredStreams = allStreams.where((s) {
      if (tab == 'live') return s.streamType == 'live' || s.streamType == '';
      if (tab == 'movies') return s.streamType == 'movies' || s.streamType == 'vod';
      if (tab == 'series' || tab == 'shows') return s.streamType == 'series';
      return true;
    }).toList();

    Map<String, List<StreamItem>> grouped = {};
    for (var stream in filteredStreams) {
      String catId = (stream.categoryId ?? '').toString().trim();
      if (catId.isEmpty) catId = 'General';
      grouped.putIfAbsent(catId, () => []).add(stream);
    }

    // If categories API returned empty, auto-extract categories from stream categoryIds
    if (categories.isEmpty && filteredStreams.isNotEmpty) {
      Set<String> uniqueCats = filteredStreams.map((s) => s.categoryId ?? 'General').toSet();
      categories = uniqueCats.map((c) => CategoryItem(categoryId: c, categoryName: c.isEmpty ? 'General' : c)).toList();
    }

    List<DashboardCategory> list = [];
    Set<String> processedCategoryIds = {};

    // Build category rows strictly matching real source categories in exact order
    for (var cat in categories) {
      List<StreamItem> matchedItems = [];
      grouped.forEach((key, streams) {
        if (key.trim().toLowerCase() == cat.categoryId.toString().trim().toLowerCase() ||
            key.trim().toLowerCase() == cat.categoryName.trim().toLowerCase()) {
          matchedItems.addAll(streams);
        }
      });

      if (matchedItems.isNotEmpty) {
        list.add(DashboardCategory(
          categoryId: cat.categoryId,
          categoryName: cat.categoryName,
          items: matchedItems,
        ));
        processedCategoryIds.add(cat.categoryId.toString().toLowerCase());
        processedCategoryIds.add(cat.categoryName.trim().toLowerCase());
      }
    }

    // Collect any remaining streams into Other if any remain unmapped
    List<StreamItem> remainingItems = [];
    grouped.forEach((catKey, items) {
      if (catKey.isNotEmpty && !processedCategoryIds.contains(catKey.toLowerCase())) {
        remainingItems.addAll(items);
      }
    });

    if (remainingItems.isNotEmpty && remainingItems.length < filteredStreams.length) {
      list.add(DashboardCategory(
        categoryId: 'other',
        categoryName: 'Other',
        items: remainingItems,
      ));
    }

    // Fallback if list is empty
    if (list.isEmpty && filteredStreams.isNotEmpty) {
      list.add(DashboardCategory(
        categoryId: 'all',
        categoryName: 'All Items',
        items: filteredStreams,
      ));
    }

    _dashboardCategories = list;
  }

  Future<void> _loadFavoritesData(String code) async {
    final liveStreams = await IptvApiClient.getStreams(code, 'live', '');
    final vodStreams = await IptvApiClient.getStreams(code, 'movies', '');
    final seriesStreams = await IptvApiClient.getStreams(code, 'series', '');

    List<StreamItem> favLive = liveStreams.where((s) => _favoriteIds.contains(s.streamId)).toList();
    List<StreamItem> favMovies = vodStreams.where((s) => _favoriteIds.contains(s.streamId)).toList();
    List<StreamItem> favSeries = seriesStreams.where((s) => _favoriteIds.contains(s.streamId)).toList();

    List<DashboardCategory> list = [];
    if (favLive.isNotEmpty) {
      list.add(DashboardCategory(categoryId: 'fav_live', categoryName: 'Live TV', items: favLive));
    }
    if (favMovies.isNotEmpty) {
      list.add(DashboardCategory(categoryId: 'fav_movies', categoryName: 'Movies', items: favMovies));
    }
    if (favSeries.isNotEmpty) {
      list.add(DashboardCategory(categoryId: 'fav_series', categoryName: 'Series', items: favSeries));
    }

    _dashboardCategories = list;
  }

  Future<void> fetchStreamsForCategory(String code, String type, String categoryId) async {
    _isLoading = true;
    _categoryStreams = [];
    notifyListeners();

    _categoryStreams = await IptvApiClient.getStreams(code, type, categoryId);
    _isLoading = false;
    notifyListeners();
  }

  Future<void> toggleFavorite(String streamId, String code) async {
    await StorageService.toggleFavorite(streamId);
    await loadFavorites();
    if (_currentTab == 'favorites') {
      await loadData(code);
    }
    notifyListeners();
  }
}
