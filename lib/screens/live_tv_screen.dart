import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../models/iptv_models.dart';
import '../providers/auth_provider.dart';
import '../providers/iptv_provider.dart';
import '../widgets/tv_focus_wrapper.dart';
import 'player_screen.dart';

class LiveTvScreen extends StatefulWidget {
  const LiveTvScreen({super.key});

  @override
  State<LiveTvScreen> createState() => _LiveTvScreenState();
}

class _LiveTvScreenState extends State<LiveTvScreen> {
  String _selectedCategoryId = 'favorites'; // Default to favorites or first category
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final iptv = Provider.of<IptvProvider>(context, listen: false);
      iptv.setTab('live', auth.activeCode);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final iptv = Provider.of<IptvProvider>(context);
    final auth = Provider.of<AuthProvider>(context);

    // Gather all live channels across categories
    List<StreamItem> allLiveChannels = [];
    for (var cat in iptv.dashboardCategories) {
      allLiveChannels.addAll(cat.items.where((item) => item.streamType != 'movies' && item.streamType != 'vod' && item.streamType != 'series'));
    }
    // Remove duplicates by streamId
    final uniqueChannels = <String, StreamItem>{};
    for (var ch in allLiveChannels) {
      uniqueChannels[ch.streamId] = ch;
    }
    final allLiveList = uniqueChannels.values.toList();

    // Favorite live channels
    final favoriteLiveChannels = allLiveList.where((ch) => iptv.favoriteIds.contains(ch.streamId)).toList();

    // Select channels based on active category
    List<StreamItem> liveChannels = [];
    if (_selectedCategoryId == 'favorites') {
      liveChannels = favoriteLiveChannels;
    } else if (_selectedCategoryId.isEmpty || _selectedCategoryId == 'all_live') {
      liveChannels = allLiveList;
    } else {
      final matchedCat = iptv.dashboardCategories.firstWhere(
        (c) => c.categoryId == _selectedCategoryId,
        orElse: () => DashboardCategory(categoryId: '', categoryName: '', items: []),
      );
      liveChannels = matchedCat.items.where((item) => item.streamType != 'movies' && item.streamType != 'vod' && item.streamType != 'series').toList();
      if (liveChannels.isEmpty) {
        liveChannels = allLiveList;
      }
    }

    final filteredChannels = liveChannels.where((ch) {
      if (_searchQuery.isEmpty) return true;
      return ch.name.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      body: Row(
        children: [
          // Left Sidebar: Server Categories & Groups with Channel Counts
          FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(),
            child: Container(
              width: 260,
              color: const Color(0xFF141414),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'CATEGORIES',
                      style: TextStyle(color: Color(0xFFE50914), fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      itemCount: iptv.dashboardCategories.length + 1, // +1 for Favorites pinned at top
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          // Pinned Favorites Tile at the very top
                          return _buildCategoryTile('favorites', 'Favorites', Icons.favorite, favoriteLiveChannels.length, autofocus: true, isFavTile: true);
                        }

                        final cat = iptv.dashboardCategories[index - 1];
                        final liveCount = cat.items.where((item) => item.streamType != 'movies' && item.streamType != 'vod' && item.streamType != 'series').length;
                        IconData icon = Icons.tv;
                        final nameLower = cat.categoryName.toLowerCase();
                        if (nameLower.contains('sport')) {
                          icon = Icons.sports_soccer;
                        } else if (nameLower.contains('news')) {
                          icon = Icons.newspaper;
                        } else if (nameLower.contains('movie') || nameLower.contains('cinema')) {
                          icon = Icons.movie;
                        } else if (nameLower.contains('kids') || nameLower.contains('animation')) {
                          icon = Icons.child_care;
                        } else if (nameLower.contains('islam') || nameLower.contains('quran')) {
                          icon = Icons.mosque;
                        } else if (nameLower.contains('music')) {
                          icon = Icons.music_note;
                        } else if (nameLower.contains('all')) {
                          icon = Icons.all_inclusive;
                        }

                        return _buildCategoryTile(cat.categoryId, cat.categoryName, icon, liveCount, autofocus: false);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          // IPTVX Right Main Area: Search Bar & Channel Grid with TV Focus & Quality Badges
          Expanded(
            child: FocusTraversalGroup(
              policy: ReadingOrderTraversalPolicy(),
              child: Column(
                children: [
                  // Search Bar with TV Remote Focus handling
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Focus(
                      focusNode: _searchFocusNode,
                      onKeyEvent: (node, event) {
                        if (event is KeyDownEvent) {
                          if (event.logicalKey == LogicalKeyboardKey.escape ||
                              event.logicalKey == LogicalKeyboardKey.goBack) {
                            node.unfocus();
                            return KeyEventResult.handled;
                          }
                          if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
                              event.logicalKey == LogicalKeyboardKey.arrowUp) {
                            node.unfocus();
                            return KeyEventResult.handled;
                          }
                        }
                        return KeyEventResult.ignored;
                      },
                      child: TextField(
                        controller: _searchController,
                        onTap: () {
                          SystemChannels.textInput.invokeMethod('TextInput.show');
                        },
                        onChanged: (val) {
                          setState(() {
                            _searchQuery = val;
                          });
                        },
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Search channel name (e.g. BEIN Sports, MBC 1)...',
                          hintStyle: const TextStyle(color: Colors.grey),
                          prefixIcon: const Icon(Icons.search, color: Colors.grey),
                          filled: true,
                          fillColor: const Color(0xFF1F1F1F),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                  ),

                  // Channels Grid View
                  Expanded(
                    child: filteredChannels.isEmpty
                        ? Center(
                            child: Text(
                              _selectedCategoryId == 'favorites' ? 'No favorite channels yet.' : 'No channels found in this category.',
                              style: const TextStyle(color: Colors.grey, fontSize: 16),
                            ),
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 180,
                              childAspectRatio: 0.9,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                            ),
                            itemCount: filteredChannels.length,
                            itemBuilder: (context, index) {
                              final channel = filteredChannels[index];
                              final isFav = iptv.favoriteIds.contains(channel.streamId);
                              final upperName = channel.name.toUpperCase();
                              String quality = 'LIVE';
                              Color badgeColor = const Color(0xFF475569);
                              if (upperName.contains('4K')) {
                                quality = '4K';
                                badgeColor = const Color(0xFFE11D48);
                              } else if (upperName.contains('FHD')) {
                                quality = 'FHD';
                                badgeColor = const Color(0xFF7C3AED);
                              } else if (upperName.contains('HD')) {
                                quality = 'HD';
                                badgeColor = const Color(0xFF2563EB);
                              }

                              return TvFocusWrapper(
                                autofocus: index == 0,
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<dynamic>(
                                      builder: (_) => PlayerScreen(
                                        streamId: channel.streamId,
                                        streamType: 'live',
                                        streamName: channel.name,
                                        containerExtension: channel.containerExtension,
                                        playlistChannels: filteredChannels,
                                        currentChannelIndex: index,
                                      ),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Builder(
                                  builder: (context) {
                                    final isFocused = Focus.of(context).hasFocus;
                                    return Container(
                                      decoration: BoxDecoration(
                                        color: isFocused ? const Color(0xFF1F1F1F) : const Color(0xFF141414),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isFocused ? const Color(0xFFE50914) : Colors.white10,
                                          width: isFocused ? 2 : 1,
                                        ),
                                      ),
                                      child: Stack(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Expanded(
                                                  child: Center(
                                                    child: channel.streamIcon != null && channel.streamIcon!.isNotEmpty
                                                        ? CachedNetworkImage(
                                                            imageUrl: channel.streamIcon!,
                                                            fit: BoxFit.contain,
                                                            width: 64,
                                                            height: 64,
                                                            memCacheWidth: 150,
                                                            memCacheHeight: 150,
                                                            errorWidget: (context, url, error) => const Icon(Icons.tv, color: Colors.white54, size: 32),
                                                          )
                                                        : const Icon(Icons.tv, color: Colors.white54, size: 32),
                                                  ),
                                                ),
                                                const SizedBox(height: 8),
                                                Text(
                                                  channel.name,
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                const Text(
                                                  'No EPG data available',
                                                  style: TextStyle(color: Colors.grey, fontSize: 10),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                          // Quality Badge Top-Right
                                          Positioned(
                                            top: 0,
                                            right: 0,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: badgeColor,
                                                borderRadius: const BorderRadius.only(
                                                  topRight: Radius.circular(10),
                                                  bottomLeft: Radius.circular(8),
                                                ),
                                              ),
                                              child: Text(
                                                quality,
                                                style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                          ),
                                          // Favorite Toggle Top-Left
                                          Positioned(
                                            top: 4,
                                            left: 4,
                                            child: GestureDetector(
                                              onTap: () {
                                                iptv.toggleFavorite(channel.streamId, auth.activeCode);
                                              },
                                              child: Container(
                                                padding: const EdgeInsets.all(4),
                                                decoration: const BoxDecoration(
                                                  color: Colors.black54,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Icon(
                                                  isFav ? Icons.favorite : Icons.favorite_border,
                                                  color: isFav ? const Color(0xFFE50914) : Colors.white70,
                                                  size: 16,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTile(String id, String title, IconData icon, int count, {bool autofocus = false, bool isFavTile = false}) {
    final isSelected = _selectedCategoryId == id;
    return TvFocusWrapper(
      autofocus: autofocus,
      onTap: () {
        setState(() {
          _selectedCategoryId = id;
        });
      },
      borderRadius: BorderRadius.circular(8),
      margin: const EdgeInsets.symmetric(vertical: 2),
      child: Builder(
        builder: (context) {
          final isFocused = Focus.of(context).hasFocus;
          if (isFocused) {
            Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150));
          }
          return Container(
            decoration: BoxDecoration(
              color: isSelected ? const Color(0xFFE50914) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: ListTile(
              leading: Icon(icon, color: isSelected || isFocused ? Colors.white : (isFavTile ? const Color(0xFFE50914) : Colors.grey), size: 20),
              title: Text(
                title,
                style: TextStyle(
                  color: isSelected || isFocused ? Colors.white : Colors.white70,
                  fontSize: 13,
                  fontWeight: isSelected || isFocused ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white24 : const Color(0xFF1F1F1F),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: isSelected || isFocused ? Colors.white : Colors.grey,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
