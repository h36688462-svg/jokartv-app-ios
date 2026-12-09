import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../models/iptv_models.dart';
import '../services/storage_service.dart';
import 'player_screen.dart';
import 'series_detail_screen.dart';
import 'vod_detail_screen.dart';

class ContinueWatchingScreen extends StatefulWidget {
  const ContinueWatchingScreen({super.key});

  @override
  State<ContinueWatchingScreen> createState() => _ContinueWatchingScreenState();
}

class _ContinueWatchingScreenState extends State<ContinueWatchingScreen> {
  List<StreamItem> _movieItems = [];
  List<StreamItem> _showItems = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final movies = await StorageService.getContinueWatching('movies');
    final shows = await StorageService.getContinueWatching('series');
    if (mounted) {
      setState(() {
        _movieItems = movies;
        _showItems = shows;
        _isLoading = false;
      });
    }
  }

  void _onStreamSelected(StreamItem item) {
    if (item.streamType == 'series') {
      Navigator.of(context).push(
        MaterialPageRoute<dynamic>(
          builder: (_) => SeriesDetailScreen(
            seriesId: item.streamId,
            seriesName: item.name,
          ),
        ),
      );
    } else if (item.streamType == 'movies' || item.streamType == 'vod') {
      Navigator.of(context).push(
        MaterialPageRoute<dynamic>(
          builder: (_) => VodDetailScreen(
            vodId: item.streamId,
            vodName: item.name,
            vodIcon: item.streamIcon,
            containerExtension: item.containerExtension,
            initialPlot: item.plot,
            initialGenre: item.genre,
            initialCast: item.cast,
            initialReleaseDate: item.releaseDate,
            initialRating: item.rating,
          ),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<dynamic>(
          builder: (_) => PlayerScreen(
            streamId: item.streamId,
            streamType: item.streamType,
            streamName: item.name,
            containerExtension: item.containerExtension,
          ),
        ),
      );
    }
  }

  void _confirmRemove(StreamItem item) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF141414),
        title: const Text('Remove from Continue Watching?', style: TextStyle(color: Colors.white, fontSize: 16)),
        content: Text('Are you sure you want to remove "${item.name}" from Continue Watching?', style: const TextStyle(color: Colors.grey, fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE50914)),
            onPressed: () async {
              Navigator.pop(context);
              await StorageService.removeProgress(item.streamId);
              _loadData();
            },
            child: const Text('Remove', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;
    final isTabletOrDesktop = screenWidth > 600;
    final rowHeight = screenHeight < 450 ? 140.0 : (isTabletOrDesktop ? 210.0 : 180.0);
    final cardWidth = screenHeight < 450 ? 95.0 : (isTabletOrDesktop ? 130.0 : 110.0);

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF141414),
        title: const Text('Continue Watching', style: TextStyle(color: Colors.white, fontSize: 18)),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFE50914)))
          : (_movieItems.isEmpty && _showItems.isEmpty)
              ? const Center(
                  child: Text('No items in progress.', style: TextStyle(color: Colors.grey, fontSize: 16)),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                  children: [
                    // Movies Sub-section
                    const Text('Movies', style: TextStyle(color: Color(0xFF3B82F6), fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    _movieItems.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: Text('No movies in progress.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                          )
                        : SizedBox(
                            height: rowHeight,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              itemCount: _movieItems.length,
                              itemBuilder: (context, index) {
                                final item = _movieItems[index];
                                return _buildCard(item, cardWidth, screenHeight);
                              },
                            ),
                          ),
                    const SizedBox(height: 16),

                    // Shows Sub-section
                    const Text('Shows', style: TextStyle(color: Color(0xFF3B82F6), fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    _showItems.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: Text('No shows in progress.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                          )
                        : SizedBox(
                            height: rowHeight,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              itemCount: _showItems.length,
                              itemBuilder: (context, index) {
                                final item = _showItems[index];
                                return _buildCard(item, cardWidth, screenHeight);
                              },
                            ),
                          ),
                  ],
                ),
    );
  }

  Widget _buildCard(StreamItem item, double cardWidth, double screenHeight) {
    return InkWell(
      onTap: () => _onStreamSelected(item),
      onLongPress: () => _confirmRemove(item),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: cardWidth,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ColoredBox(
                      color: const Color(0xFF1F1F1F),
                      child: item.streamIcon != null && item.streamIcon!.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: item.streamIcon!,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              memCacheWidth: 200,
                              memCacheHeight: 300,
                              errorWidget: (_, __, ___) => _buildPlaceholder(),
                              placeholder: (_, __) => _buildPlaceholder(),
                            )
                          : _buildPlaceholder(),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: screenHeight < 450 ? 10 : 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () => _confirmRemove(item),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder() {
    return const ColoredBox(
      color: Color(0xFF1F1F1F),
      child: Center(
        child: Icon(Icons.movie_outlined, color: Colors.white24, size: 32),
      ),
    );
  }
}
