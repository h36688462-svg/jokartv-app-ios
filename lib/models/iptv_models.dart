class StreamItem {
  final String streamId;
  final String name;
  final String? streamIcon;
  final String streamType; // "live", "movies", or "series"
  final String? categoryId;
  final String? rating;
  final String? containerExtension;
  final String? plot;
  final String? genre;
  final String? cast;
  final String? releaseDate;
  final String? director;
  final String? duration;

  StreamItem({
    required this.streamId,
    required this.name,
    this.streamIcon,
    required this.streamType,
    this.categoryId,
    this.rating,
    this.containerExtension,
    this.plot,
    this.genre,
    this.cast,
    this.releaseDate,
    this.director,
    this.duration,
  });

  factory StreamItem.fromJson(Map<String, dynamic> json, String type, {String? host}) {
    final id = (json['stream_id'] ?? json['vod_id'] ?? json['series_id'] ?? json['id'] ?? '').toString();
    final title = (json['name'] ?? json['title'] ?? 'Unknown').toString();
    var icon = (json['stream_icon'] ?? json['cover'] ?? json['logo'] ?? json['movie_image'])?.toString();
    
    if (icon != null && icon.isNotEmpty) {
      icon = icon.trim();
      if (icon.startsWith('//')) {
        icon = 'http:$icon';
      } else if (icon.startsWith('/')) {
        if (host != null && host.isNotEmpty) {
          String base = host;
          if (base.endsWith('/')) base = base.substring(0, base.length - 1);
          icon = '$base$icon';
        } else {
          icon = null;
        }
      }
    }

    final catId = (json['category_id'] ?? '').toString().trim();
    final extension = json['container_extension']?.toString();
    final plot = (json['plot'] ?? json['description'] ?? json['overview'] ?? json['summary'])?.toString();
    final genre = (json['genre'] ?? json['category_name'])?.toString();
    final cast = (json['cast'] ?? json['actors'])?.toString();
    final releaseDate = (json['releasedate'] ?? json['release_date'])?.toString();
    final director = (json['director'] ?? json['directors'])?.toString();
    final duration = (json['duration'] ?? json['duration_secs'])?.toString();

    return StreamItem(
      streamId: id,
      name: title,
      streamIcon: (icon != null && icon.isNotEmpty && !icon.startsWith('/')) ? icon : null,
      streamType: type,
      categoryId: catId,
      rating: json['rating']?.toString(),
      containerExtension: extension,
      plot: plot,
      genre: genre,
      cast: cast,
      releaseDate: releaseDate,
      director: director,
      duration: duration,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'stream_id': streamId,
      'name': name,
      'stream_icon': streamIcon,
      'stream_type': streamType,
      'category_id': categoryId,
      'rating': rating,
      'container_extension': containerExtension,
      'plot': plot,
      'genre': genre,
      'cast': cast,
      'releasedate': releaseDate,
      'director': director,
      'duration': duration,
    };
  }
}

class CategoryItem {
  final String categoryId;
  final String categoryName;

  CategoryItem({
    required this.categoryId,
    required this.categoryName,
  });

  factory CategoryItem.fromJson(Map<String, dynamic> json) {
    return CategoryItem(
      categoryId: (json['category_id'] ?? json['id'] ?? '').toString().trim(),
      categoryName: (json['category_name'] ?? json['name'] ?? 'General').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'category_id': categoryId,
      'category_name': categoryName,
    };
  }
}

class DashboardCategory {
  final String categoryId;
  final String categoryName;
  final List<StreamItem> items;

  DashboardCategory({
    required this.categoryId,
    required this.categoryName,
    required this.items,
  });
}

class EpisodeItem {
  final String id;
  final String episodeNum;
  final String title;
  final String containerExtension;
  final String? info;

  EpisodeItem({
    required this.id,
    required this.episodeNum,
    required this.title,
    required this.containerExtension,
    this.info,
  });

  factory EpisodeItem.fromJson(Map<String, dynamic> json) {
    return EpisodeItem(
      id: (json['id'] ?? json['episode_id'] ?? '').toString(),
      episodeNum: (json['episode_num'] ?? '1').toString(),
      title: (json['title'] ?? 'Episode').toString(),
      containerExtension: (json['container_extension'] ?? 'mp4').toString(),
      info: json['info']?['plot']?.toString(),
    );
  }
}

class SeriesSeason {
  final String seasonNumber;
  final String name;
  final List<EpisodeItem> episodes;

  SeriesSeason({
    required this.seasonNumber,
    required this.name,
    required this.episodes,
  });
}

class SeriesDetails {
  final String name;
  final String cover;
  final String plot;
  final String genre;
  final String cast;
  final String releaseDate;
  final String rating;
  final List<String> seasonList;
  final Map<String, List<EpisodeItem>> episodesMap;
  Map<String, List<EpisodeItem>> get seasonsMap => episodesMap;

  SeriesDetails({
    required this.name,
    required this.cover,
    required this.plot,
    required this.genre,
    required this.cast,
    required this.releaseDate,
    required this.rating,
    required this.seasonList,
    required this.episodesMap,
  });

  factory SeriesDetails.fromJson(Map<String, dynamic> json) {
    final info = json['info'] as Map<String, dynamic>? ?? {};
    final episodesData = json['episodes'] as Map<String, dynamic>? ?? {};

    var cover = (info['cover'] ?? info['movie_image'] ?? '').toString();
    if (cover.startsWith('//')) cover = 'http:$cover';

    List<String> seasons = [];
    Map<String, List<EpisodeItem>> epsMap = {};

    episodesData.forEach((seasonNum, epsList) {
      seasons.add(seasonNum);
      if (epsList is List) {
        epsMap[seasonNum] = epsList
            .whereType<Map<String, dynamic>>()
            .map((e) => EpisodeItem.fromJson(e))
            .toList();
      } else {
        epsMap[seasonNum] = [];
      }
    });

    return SeriesDetails(
      name: (info['name'] ?? '').toString(),
      cover: cover,
      plot: (info['plot'] ?? '').toString(),
      genre: (info['genre'] ?? '').toString(),
      cast: (info['cast'] ?? '').toString(),
      releaseDate: (info['releaseDate'] ?? '').toString(),
      rating: (info['rating'] ?? '').toString(),
      seasonList: seasons,
      episodesMap: epsMap,
    );
  }
}

class VodDetails {
  final String name;
  final String cover;
  final String plot;
  final String cast;
  final String director;
  final String genre;
  final String releaseDate;
  final String rating;
  final String containerExtension;

  VodDetails({
    required this.name,
    required this.cover,
    required this.plot,
    required this.cast,
    required this.director,
    required this.genre,
    required this.releaseDate,
    required this.rating,
    required this.containerExtension,
  });

  factory VodDetails.fromJson(Map<String, dynamic> json) {
    final info = json['info'] as Map<String, dynamic>? ?? {};
    var cover = (info['movie_image'] ?? info['cover'] ?? '').toString();
    if (cover.startsWith('//')) cover = 'http:$cover';

    return VodDetails(
      name: (info['name'] ?? '').toString(),
      cover: cover,
      plot: (info['plot'] ?? '').toString(),
      cast: (info['cast'] ?? '').toString(),
      director: (info['director'] ?? '').toString(),
      genre: (info['genre'] ?? '').toString(),
      releaseDate: (info['releasedate'] ?? '').toString(),
      rating: (info['rating'] ?? '').toString(),
      containerExtension: (json['movie_data']?['container_extension'] ?? 'mp4').toString(),
    );
  }
}

class UserAccount {
  final String id;
  final String name;
  final String url;
  final String username;
  final String password;
  final String sourceType; // 'xtream', 'm3u'

  UserAccount({
    String? id,
    required this.name,
    required this.url,
    required this.username,
    required this.password,
    this.sourceType = 'xtream',
  }) : id = id ?? DateTime.now().millisecondsSinceEpoch.toString();

  factory UserAccount.fromJson(Map<String, dynamic> json) {
    return UserAccount(
      id: (json['id'] ?? DateTime.now().millisecondsSinceEpoch.toString()).toString(),
      name: (json['name'] ?? json['username'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      password: (json['password'] ?? '').toString(),
      sourceType: (json['sourceType'] ?? (json['isM3u'] == true ? 'm3u' : 'xtream')).toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'url': url,
      'username': username,
      'password': password,
      'sourceType': sourceType,
    };
  }
}
