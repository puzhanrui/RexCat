import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/douban_service.dart';
import '../api/node_cat_client.dart';
import '../api/tmdb_config.dart';
import '../api/tmdb_service.dart';
import '../core/models/search_entry.dart';
import '../core/models/video_item.dart';
import '../data/cache_store.dart';
import '../data/match_collector.dart';
import '../data/store.dart';
import '../data/user_library.dart';
import '../engine/runtime.dart';
import '../ui/config/config_page.dart';
import '../ui/detail/video_detail_page.dart';
import '../ui/log/log_center_page.dart';
import '../ui/player/play_settings_page.dart';
import '../ui/settings/account_management_page.dart';
import '../ui/settings/backup_restore_page.dart';
import '../ui/settings/danmu_sources_page.dart';
import '../ui/settings/general_settings_pages.dart';
import '../ui/shell/data_storage_page.dart';
import '../ui/subscribe/sources_page.dart';

// RxxCat v2：界面全部按 Rex 参考图/视频重新编写，不沿用 CatFlix 页面。
// 底下只接原有数据与引擎（TMDB/豆瓣、猫源搜索、历史收藏、站点清单），
// 详情与播放暂时仍走既有功能页（无 Rex 画面依据，待补录后重写）。

const Color _ink = Color(0xFF141318);
const Color _sub = Color(0xFF8A8794);

BoxDecoration _bg() => const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFFF7EAF1),
          Color(0xFFEDE7F6),
          Color(0xFFEDF2FA),
        ],
      ),
    );

Map<String, String>? _picHeaders(String url) =>
    url.contains('doubanio.com')
        ? const <String, String>{'Referer': 'https://movie.douban.com/'}
        : null;

Widget _cover(String url, {BoxFit fit = BoxFit.cover}) {
  if (url.isEmpty) {
    return Container(
      color: const Color(0xFFDDD9E6),
      child: const Icon(Icons.movie_outlined, color: _sub, size: 34),
    );
  }
  return Image.network(
    url,
    fit: fit,
    headers: _picHeaders(url),
    errorBuilder: (_, __, ___) => Container(
      color: const Color(0xFFDDD9E6),
      child: const Icon(Icons.movie_outlined, color: _sub, size: 34),
    ),
  );
}

String _scoreOf(VideoItem it) {
  if (it.tmdbScore != null && it.tmdbScore! > 0) {
    return it.tmdbScore!.toStringAsFixed(1);
  }
  final m = RegExp(r'(\d\.\d)').firstMatch(it.remarks);
  return m?.group(1) ?? '';
}

void _openDetail(BuildContext context, Store store, VideoItem item) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => VideoDetailPage(store: store, target: item),
  ));
}

class RexShell extends StatefulWidget {
  const RexShell({super.key, required this.store, required this.cacheStore});
  final Store store;
  final CacheStore cacheStore;

  @override
  State<RexShell> createState() => _RexShellState();
}

class _RexShellState extends State<RexShell> {
  int _tab = 0;

  static const List<(String, IconData)> _tabs = <(String, IconData)>[
    ('发现', Icons.account_circle_rounded),
    ('我的', Icons.person_rounded),
    ('资源库', Icons.inventory_2_rounded),
    ('设置', Icons.settings_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = _tab == 0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: dark ? const Color(0xFF0B120E) : const Color(0xFFF3EAF3),
        body: Stack(
          children: <Widget>[
            Positioned.fill(
              child: switch (_tab) {
                0 => _DiscoverPage(store: widget.store),
                1 => _MyPage(store: widget.store),
                2 => _LibraryPage(store: widget.store),
                _ => _SettingsPage(store: widget.store),
              },
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Expanded(child: _capsule(dark)),
                      const SizedBox(width: 12),
                      _roundButton(dark),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _capsule(bool dark) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(34),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: 66,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: dark
                ? Colors.black.withOpacity(0.42)
                : Colors.white.withOpacity(0.55),
            borderRadius: BorderRadius.circular(34),
            border: Border.all(
              color: dark
                  ? Colors.white.withOpacity(0.14)
                  : Colors.white.withOpacity(0.7),
            ),
          ),
          child: Row(
            children: <Widget>[
              for (var i = 0; i < _tabs.length; i++)
                Expanded(child: _tabItem(i, dark)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabItem(int i, bool dark) {
    final selected = i == _tab;
    final fg = dark ? Colors.white : _ink;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _tab = i),
      child: Container(
        decoration: selected
            ? BoxDecoration(
                color: dark
                    ? Colors.white.withOpacity(0.20)
                    : Colors.black.withOpacity(0.09),
                borderRadius: BorderRadius.circular(28),
              )
            : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(_tabs[i].$2, size: 27, color: fg),
            const SizedBox(height: 1),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(_tabs[i].$1,
                    style: TextStyle(fontSize: 11, color: fg, height: 1)),
                if (selected)
                  Icon(Icons.unfold_more_rounded, size: 11, color: fg),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _roundButton(bool dark) {
    final isLibrary = _tab == 2;
    return GestureDetector(
      onTap: () {
        if (isLibrary) {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => SourcesPage(store: widget.store),
          ));
        } else {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => RexSearchPage(store: widget.store),
          ));
        }
      },
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dark
                  ? Colors.black.withOpacity(0.42)
                  : Colors.white.withOpacity(0.55),
              border: Border.all(
                color: dark
                    ? Colors.white.withOpacity(0.14)
                    : Colors.white.withOpacity(0.7),
              ),
            ),
            child: Icon(
              isLibrary ? Icons.add_to_drive_rounded : Icons.search_rounded,
              size: 30,
              color: dark ? Colors.white : _ink,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- 发现 ----------------

class _DiscoverPage extends StatefulWidget {
  const _DiscoverPage({required this.store});
  final Store store;

  @override
  State<_DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<_DiscoverPage> {
  final Map<String, List<VideoItem>> _sections =
      <String, List<VideoItem>>{};
  int _hero = 0;
  bool _loading = true;

  static const List<String> _names = <String>[
    TmdbService.sectionWeekly,
    TmdbService.sectionToday,
    TmdbService.sectionHotTv,
    TmdbService.sectionTopMovie,
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cfg = TmdbConfig.instance;
    final useTmdb = cfg.homeEnabled && cfg.apiKey.isNotEmpty;
    final tmdb = TmdbService.fromConfig(cfg);
    final douban = DoubanService();
    for (final name in _names) {
      List<VideoItem> items;
      if (useTmdb) {
        items = await tmdb.fetch(name);
      } else {
        items = await douban.fetch(
          name == TmdbService.sectionTopMovie
              ? DoubanService.sectionTop
              : name == TmdbService.sectionHotTv
                  ? DoubanService.sectionTv
                  : DoubanService.sectionHot,
        );
      }
      if (!mounted) return;
      setState(() {
        _sections[name] = items;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final heroItems = (_sections[_names[0]] ?? const <VideoItem>[])
        .take(10)
        .toList();
    return Container(
      color: const Color(0xFF0B120E),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 110),
        children: <Widget>[
          if (heroItems.isEmpty)
            SizedBox(
              height: 560,
              child: Center(
                child: _loading
                    ? const CircularProgressIndicator(color: Colors.white54)
                    : const Text('暂无发现数据，下拉稍后再试',
                        style: TextStyle(color: Colors.white70)),
              ),
            )
          else
            _heroBlock(heroItems),
          _continueWatching(),
          for (final name in _names.skip(1))
            if ((_sections[name] ?? const <VideoItem>[]).isNotEmpty)
              _posterRow(name, _sections[name]!),
        ],
      ),
    );
  }

  Widget _heroBlock(List<VideoItem> items) {
    final current = items[_hero.clamp(0, items.length - 1)];
    return Column(
      children: <Widget>[
        SizedBox(
          height: 600,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              PageView.builder(
                itemCount: items.length,
                onPageChanged: (i) => setState(() => _hero = i),
                itemBuilder: (_, i) {
                  final it = items[i];
                  return GestureDetector(
                    onTap: () => _openDetail(context, widget.store, it),
                    child: _cover(
                        it.heroPic.isNotEmpty ? it.heroPic : it.pic),
                  );
                },
              ),
              IgnorePointer(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Color(0x66000000),
                        Colors.transparent,
                        Color(0xE60B120E),
                      ],
                      stops: <double>[0, 0.45, 1],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 28,
                right: 28,
                bottom: 34,
                child: IgnorePointer(
                  child: Column(
                    children: <Widget>[
                      Text(
                        current.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        <String>[
                          if (current.remarks.isNotEmpty) current.remarks,
                          if (current.year.isNotEmpty) current.year,
                        ].join(' · '),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 16),
                      ),
                      if (_scoreOf(current).isNotEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0xFF01B4E4),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('TMDB',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(width: 6),
                            Text(_scoreOf(current),
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 15)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            for (var i = 0; i < items.length; i++)
              Container(
                width: i == _hero ? 9 : 7,
                height: i == _hero ? 9 : 7,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i == _hero
                      ? Colors.white
                      : Colors.white.withOpacity(0.35),
                ),
              ),
          ],
        ),
        const SizedBox(height: 26),
      ],
    );
  }

  Widget _continueWatching() {
    return AnimatedBuilder(
      animation: UserLibrary.instance,
      builder: (context, _) {
        final history = UserLibrary.instance.history;
        if (history.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _sectionTitle('继续观看', dark: true),
            SizedBox(
              height: 168,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: history.length,
                itemBuilder: (_, i) {
                  final e = history[i];
                  final pos = Duration(seconds: e.positionSeconds.round());
                  final mm = pos.inMinutes.toString().padLeft(2, '0');
                  final ss =
                      (pos.inSeconds % 60).toString().padLeft(2, '0');
                  return GestureDetector(
                    onTap: () =>
                        _openDetail(context, widget.store, e.toVideoItem()),
                    child: Container(
                      width: 252,
                      margin: const EdgeInsets.only(right: 14),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            _cover(e.pic),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: <Color>[
                                    Colors.transparent,
                                    Color(0x99000000),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              left: 14,
                              right: 14,
                              bottom: 12,
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(e.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 3),
                                  Text('看到 $mm:$ss',
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 14)),
                                  const SizedBox(height: 8),
                                  Container(
                                    height: 3,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.35),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                    child: FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: 0.4,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(2),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 30),
          ],
        );
      },
    );
  }

  Widget _posterRow(String title, List<VideoItem> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sectionTitle(title, dark: true),
        SizedBox(
          height: 218,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final it = items[i];
              return GestureDetector(
                onTap: () => _openDetail(context, widget.store, it),
                child: Container(
                  width: 118,
                  margin: const EdgeInsets.only(right: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                            width: 118, height: 166, child: _cover(it.pic)),
                      ),
                      const SizedBox(height: 8),
                      Text(it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                      Text(
                        <String>[
                          if (it.year.isNotEmpty) it.year,
                          if (_scoreOf(it).isNotEmpty) _scoreOf(it),
                        ].join(' · '),
                        style: const TextStyle(
                            color: Colors.white60, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 30),
      ],
    );
  }
}

Widget _sectionTitle(String title, {bool dark = false, Widget? trailing}) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(title,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w700,
                color: dark ? Colors.white : _ink,
              )),
        ),
        trailing ??
            Icon(Icons.chevron_right_rounded,
                color: dark ? Colors.white : _sub, size: 26),
      ],
    ),
  );
}

// ---------------- 我的 ----------------

class _MyPage extends StatelessWidget {
  const _MyPage({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sunday = now.subtract(Duration(days: now.weekday % 7));
    const weekNames = <String>['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    return Container(
      decoration: _bg(),
      child: AnimatedBuilder(
        animation: UserLibrary.instance,
        builder: (context, _) {
          final lib = UserLibrary.instance;
          final todayHistory = lib.history
              .where((e) =>
                  e.updatedAt.year == now.year &&
                  e.updatedAt.month == now.month &&
                  e.updatedAt.day == now.day)
              .toList();
          final hours = todayHistory.fold<double>(
                  0, (a, e) => a + e.positionSeconds) /
              3600;
          return ListView(
            padding: EdgeInsets.fromLTRB(
                16, MediaQuery.of(context).padding.top + 14, 16, 120),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: <Color>[
                        Color(0xFFB388FF),
                        Color(0xFFFF8AAB),
                      ]),
                    ),
                    child: const Icon(Icons.auto_awesome_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Text('默认环境',
                      style: TextStyle(
                          fontSize: 21, fontWeight: FontWeight.w700, color: _ink)),
                  const Icon(Icons.unfold_more_rounded, color: _ink),
                  const Spacer(),
                  const Text('编辑',
                      style: TextStyle(fontSize: 17, color: _ink)),
                ],
              ),
              const SizedBox(height: 26),
              Row(
                children: <Widget>[
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: _dayCell(
                        sunday.add(Duration(days: i)),
                        weekNames[i],
                        sunday.add(Duration(days: i)).day == now.day,
                      ),
                    ),
                  const SizedBox(width: 6),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      border: Border.all(color: _ink, width: 2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.arrow_outward_rounded,
                        size: 20, color: _ink),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _card(
                child: Column(
                  children: <Widget>[
                    const Icon(Icons.tv_outlined, size: 42, color: _sub),
                    const SizedBox(height: 14),
                    const Text('这天没有播出的剧',
                        style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                            color: _ink)),
                    const SizedBox(height: 8),
                    const Text('换一天看看，或者去日历里添加追剧',
                        style: TextStyle(fontSize: 15, color: _sub)),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _card(
                color: Colors.white.withOpacity(0.82),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Text('今天',
                            style: TextStyle(fontSize: 16, color: _ink)),
                        const Spacer(),
                        Text('${now.year}年${now.month}月${now.day}日',
                            style: const TextStyle(
                                fontSize: 16, color: _ink)),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _stat(hours.toStringAsFixed(1), '小时'),
                    _stat('${todayHistory.length}', '部电影'),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        _stat('${lib.following.length}', '集剧'),
                        const Spacer(),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                for (var i = 0; i < 24; i++)
                                  Container(
                                    width: 5,
                                    height: 5,
                                    margin: const EdgeInsets.only(left: 5),
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0xFFCFCBD8),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const SizedBox(
                              width: 235,
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: <Widget>[
                                  Text('00:00',
                                      style: TextStyle(
                                          fontSize: 12, color: _sub)),
                                  Text('12:00',
                                      style: TextStyle(
                                          fontSize: 12, color: _sub)),
                                  Text('24:00',
                                      style: TextStyle(
                                          fontSize: 12, color: _sub)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (var i = 0; i < 3; i++)
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == 0 ? _ink : const Color(0xFFC9C4D4),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Text('历史观看',
                            style: TextStyle(fontSize: 17, color: _ink)),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(Icons.lock_rounded, size: 13, color: _sub),
                              SizedBox(width: 4),
                              Text('近 7 天',
                                  style:
                                      TextStyle(fontSize: 13, color: _sub)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    if (lib.history.isEmpty)
                      const Center(
                        child: Column(
                          children: <Widget>[
                            Icon(Icons.grid_view_rounded,
                                size: 44, color: Color(0xFFC9C4D4)),
                            SizedBox(height: 14),
                            Text('暂无观看记录',
                                style: TextStyle(fontSize: 15, color: _sub)),
                          ],
                        ),
                      )
                    else
                      SizedBox(
                        height: 150,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: lib.history.length,
                          itemBuilder: (_, i) {
                            final e = lib.history[i];
                            return GestureDetector(
                              onTap: () => _openDetail(
                                  context, store, e.toVideoItem()),
                              child: Container(
                                width: 92,
                                margin: const EdgeInsets.only(right: 12),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: <Widget>[
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: SizedBox(
                                          width: 92,
                                          height: 118,
                                          child: _cover(e.pic)),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(e.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 13, color: _ink)),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              Row(
                children: <Widget>[
                  Text('待看  ${lib.favorites.length}',
                      style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                          color: _ink)),
                  const Icon(Icons.chevron_right_rounded, color: _sub),
                  const Spacer(),
                  const Icon(Icons.more_horiz_rounded, color: _sub),
                ],
              ),
              const SizedBox(height: 14),
              if (lib.favorites.isEmpty)
                const Text('还没有待看的影片',
                    style: TextStyle(fontSize: 15, color: _sub))
              else
                SizedBox(
                  height: 150,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: lib.favorites.length,
                    itemBuilder: (_, i) {
                      final e = lib.favorites[i];
                      return GestureDetector(
                        onTap: () =>
                            _openDetail(context, store, e.toVideoItem()),
                        child: Container(
                          width: 92,
                          margin: const EdgeInsets.only(right: 12),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: _cover(e.pic),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _dayCell(DateTime day, String name, bool today) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: today
          ? BoxDecoration(
              color: Colors.white.withOpacity(0.85),
              borderRadius: BorderRadius.circular(14),
            )
          : null,
      child: Column(
        children: <Widget>[
          Text('${day.day}',
              style: const TextStyle(
                  fontSize: 19, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 3),
          Text(name,
              style: TextStyle(
                  fontSize: 13,
                  color: today ? const Color(0xFFFF3B5C) : _ink)),
        ],
      ),
    );
  }

  Widget _stat(String value, String unit) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: <Widget>[
          Text(value,
              style: const TextStyle(
                  fontSize: 34, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(width: 8),
          Text(unit, style: const TextStyle(fontSize: 17, color: _sub)),
        ],
      ),
    );
  }
}

Widget _card({required Widget child, Color? color}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: color ?? Colors.white.withOpacity(0.55),
      borderRadius: BorderRadius.circular(28),
    ),
    child: child,
  );
}

// ---------------- 资源库 ----------------

class _LibraryPage extends StatelessWidget {
  const _LibraryPage({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: _bg(),
      child: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final sites = store.sites;
          return ListView(
            padding: EdgeInsets.fromLTRB(
                16, MediaQuery.of(context).padding.top + 18, 16, 120),
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Expanded(
                    child: Text('资源库',
                        style: TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w800,
                            color: _ink)),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute<void>(
                      builder: (_) => SourcesPage(store: store),
                    )),
                    child: const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text('编辑',
                          style: TextStyle(fontSize: 18, color: _ink)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 34),
              const Row(
                children: <Widget>[
                  Text('模块',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: _sub)),
                  SizedBox(width: 8),
                  Icon(Icons.swap_vert_rounded, color: _sub, size: 20),
                ],
              ),
              const SizedBox(height: 16),
              if (sites.isEmpty)
                _card(
                  child: Column(
                    children: <Widget>[
                      const Icon(Icons.inventory_2_outlined,
                          size: 44, color: _sub),
                      const SizedBox(height: 14),
                      const Text('还没有模块，先添加一个猫源',
                          style: TextStyle(fontSize: 16, color: _ink)),
                      const SizedBox(height: 16),
                      FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: _ink,
                            foregroundColor: Colors.white),
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute<void>(
                          builder: (_) => SourcesPage(store: store),
                        )),
                        child: const Text('添加猫源'),
                      ),
                    ],
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: 1.12,
                  ),
                  itemCount: sites.length,
                  itemBuilder: (_, i) {
                    final site = sites[i];
                    final kind = site.isLiveSite
                        ? '直播'
                        : site.isMusicSite
                            ? '音乐'
                            : '点播';
                    return GestureDetector(
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute<void>(
                        builder: (_) => RexSearchPage(
                            store: store, initialSiteKey: site.key),
                      )),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.72),
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.05),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                      Icons.grid_view_rounded,
                                      color: _ink,
                                      size: 24),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.05),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(site.kindLabel,
                                      style: const TextStyle(
                                          fontSize: 12, color: _sub)),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(site.fullName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: _ink)),
                            const SizedBox(height: 5),
                            Text('$kind · ${site.isSearchable ? '可搜索' : '浏览'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13, color: _sub)),
                            Text(site.key,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12, color: _sub)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------- 设置 ----------------

class _SettingsPage extends StatelessWidget {
  const _SettingsPage({required this.store});
  final Store store;

  void _push(BuildContext context, Widget page) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: _bg(),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
            16, MediaQuery.of(context).padding.top + 18, 16, 120),
        children: <Widget>[
          const Text('设置',
              style: TextStyle(
                  fontSize: 40, fontWeight: FontWeight.w800, color: _ink)),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: () => _push(context, DataStoragePage(store: store)),
            child: _card(
              color: Colors.white.withOpacity(0.72),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Text('空间占用',
                          style: TextStyle(fontSize: 17, color: _sub)),
                      const Spacer(),
                      AnimatedBuilder(
                        animation: UserLibrary.instance,
                        builder: (_, __) => Text(
                            '${UserLibrary.instance.history.length} 条记录',
                            style: const TextStyle(
                                fontSize: 19, color: _ink)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Row(
                      children: <Widget>[
                        _barSegment(46, const Color(0xFFFF9500)),
                        _barSegment(3, const Color(0xFF0A84FF)),
                        _barSegment(3, const Color(0xFF30D158)),
                        _barSegment(48, const Color(0xFF9A97A3)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: <Widget>[
                      _legend(const Color(0xFF5E5CE6), '视频'),
                      _legend(const Color(0xFFFF9500), '图片'),
                      _legend(const Color(0xFF0A84FF), '资源库'),
                      _legend(const Color(0xFF30D158), '下载'),
                      _legend(const Color(0xFF64D2FF), 'AI 模型'),
                      _legend(const Color(0xFF9A97A3), '其他'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: _miniCard(
                  context,
                  icon: Icons.cloud_rounded,
                  iconColor: const Color(0xFF4DA3FF),
                  title: '备份同步',
                  status: '本地',
                  statusColor: const Color(0xFF30D158),
                  page: const BackupRestorePage(),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _miniCard(
                  context,
                  icon: Icons.check_box_rounded,
                  iconColor: const Color(0xFFBF5AF2),
                  title: 'Trakt',
                  status: '账号管理',
                  statusColor: const Color(0xFFB9B5C4),
                  page: const AccountManagementPage(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _card(
            color: Colors.white.withOpacity(0.72),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.auto_awesome_rounded,
                        color: _ink, size: 26),
                    const SizedBox(width: 10),
                    const Text('认识 RxxCat',
                        style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: _ink)),
                    const Spacer(),
                    GestureDetector(
                      onTap: () =>
                          _push(context, const AppearanceSettingsPage()),
                      child: const Text('了解更多',
                          style: TextStyle(fontSize: 15, color: _sub)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('让影片发现、观看记录和媒体资源，在 RxxCat 相遇。',
                    style: TextStyle(fontSize: 17, height: 1.45, color: _ink)),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(27)),
                    ),
                    onPressed: () =>
                        _push(context, const PlaySettingsPage()),
                    child: const Text('查看播放设置',
                        style: TextStyle(fontSize: 17)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          const Text('播放体验',
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w600, color: _sub)),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              _tile(context, Icons.tune_rounded, '播放',
                  const PlaySettingsPage()),
              _tile(context, Icons.smart_display_outlined, '音画',
                  const PlaySettingsPage()),
              _tile(context, Icons.touch_app_outlined, '操控',
                  const PlaySettingsPage()),
              _tile(context, Icons.subtitles_outlined, '弹幕',
                  const DanmuSourcesPage()),
            ],
          ),
          const SizedBox(height: 30),
          const Text('使用偏好',
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w600, color: _sub)),
          const SizedBox(height: 14),
          _rows(context, <(IconData, String, Widget)>[
            (Icons.palette_outlined, '外观', const AppearanceSettingsPage()),
            (Icons.home_outlined, '首页与导航', const HomeNavSettingsPage()),
            (Icons.search_rounded, '搜索与输入',
                const SearchInputSettingsPage()),
            (Icons.dns_outlined, '猫源配置', const ConfigPage()),
            (Icons.storage_outlined, '数据与存储',
                DataStoragePage(store: store)),
            (Icons.receipt_long_outlined, '日志中心', const LogCenterPage()),
          ]),
          const SizedBox(height: 22),
          const Center(
            child: Text('RxxCat 1.0.1',
                style: TextStyle(fontSize: 13, color: _sub)),
          ),
        ],
      ),
    );
  }

  Widget _barSegment(int flex, Color color) => Expanded(
        flex: flex,
        child: Container(height: 20, color: color),
      );

  Widget _legend(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 15, color: _ink)),
      ],
    );
  }

  Widget _miniCard(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String status,
    required Color statusColor,
    required Widget page,
  }) {
    return GestureDetector(
      onTap: () => _push(context, page),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.72),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, size: 46, color: iconColor),
            const SizedBox(height: 18),
            Text(title,
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: _ink)),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, color: statusColor),
                ),
                const SizedBox(width: 7),
                Text(status,
                    style: const TextStyle(fontSize: 15, color: _ink)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(
      BuildContext context, IconData icon, String label, Widget page) {
    return Expanded(
      child: GestureDetector(
        onTap: () => _push(context, page),
        child: Container(
          margin: const EdgeInsets.only(right: 10),
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.62),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: <Widget>[
              Icon(icon, size: 34, color: _ink),
              const SizedBox(height: 10),
              Text(label, style: const TextStyle(fontSize: 15, color: _ink)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rows(BuildContext context, List<(IconData, String, Widget)> rows) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.72),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        children: <Widget>[
          for (var i = 0; i < rows.length; i++) ...<Widget>[
            ListTile(
              leading: Icon(rows[i].$1, color: _ink),
              title: Text(rows[i].$2,
                  style: const TextStyle(fontSize: 17, color: _ink)),
              trailing: const Icon(Icons.chevron_right_rounded, color: _sub),
              onTap: () => _push(context, rows[i].$3),
            ),
            if (i != rows.length - 1)
              const Divider(height: 1, indent: 56, color: Color(0xFFE7E2EE)),
          ],
        ],
      ),
    );
  }
}

// ---------------- 搜索 ----------------

class RexSearchPage extends StatefulWidget {
  const RexSearchPage({super.key, required this.store, this.initialSiteKey});
  final Store store;
  final String? initialSiteKey;

  @override
  State<RexSearchPage> createState() => _RexSearchPageState();
}

class _RexSearchPageState extends State<RexSearchPage> {
  final TextEditingController _controller = TextEditingController();
  final MatchCollector _collector = MatchCollector();
  List<VideoItem> _movies = const <VideoItem>[];
  List<VideoItem> _tvs = const <VideoItem>[];
  SearchProgress? _progress;
  bool _searched = false;
  int _serial = 0;
  String _type = '不限';
  String _year = '不限';

  @override
  void initState() {
    super.initState();
    _loadBoard();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadBoard() async {
    final cfg = TmdbConfig.instance;
    final useTmdb = cfg.homeEnabled && cfg.apiKey.isNotEmpty;
    final tmdb = TmdbService.fromConfig(cfg);
    final douban = DoubanService();
    final movies = useTmdb
        ? await tmdb.fetch(TmdbService.sectionTopMovie)
        : await douban.fetch(DoubanService.sectionHot);
    final tvs = useTmdb
        ? await tmdb.fetch(TmdbService.sectionHotTv)
        : await douban.fetch(DoubanService.sectionTv);
    if (!mounted) return;
    setState(() {
      _movies = movies;
      _tvs = tvs;
    });
  }

  Future<void> _submit(String keyword) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return;
    FocusScope.of(context).unfocus();
    final serial = ++_serial;
    setState(() {
      _searched = true;
      _progress =
          const SearchProgress(searched: 0, total: 0, found: 0);
    });
    final client = NodeCatClient(manager: AppRuntime.instance.manager);
    await for (final p in _collector.fanOut(
      widget.store.sites,
      kw,
      fetcher: (site) => client.search(site, kw),
      serial: serial,
      currentSerial: () => _serial,
      forceIncludeKey: widget.initialSiteKey,
    )) {
      if (!mounted || serial != _serial) return;
      setState(() => _progress = p);
    }
  }

  List<VideoItem> _filtered(List<VideoItem> items) {
    return items.where((it) {
      if (_year != '不限' && it.year.isNotEmpty && it.year != _year) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: _bg(),
        child: Stack(
          children: <Widget>[
            ListView(
              padding: EdgeInsets.fromLTRB(
                  0, MediaQuery.of(context).padding.top + 12, 0, 130),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: <Widget>[
                      _filterPill('类型：$_type', () {
                        setState(() {
                          _type = _type == '不限'
                              ? '电影'
                              : _type == '电影'
                                  ? '剧集'
                                  : '不限';
                        });
                      }),
                      const SizedBox(width: 10),
                      _filterPill('分类：不限', () {}),
                      const SizedBox(width: 10),
                      _filterPill('年份：$_year', () {
                        setState(() {
                          final y = DateTime.now().year;
                          _year = _year == '不限'
                              ? '$y'
                              : _year == '$y'
                                  ? '${y - 1}'
                                  : '不限';
                        });
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                if (_searched) _results() else _board(),
              ],
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(
                    children: <Widget>[
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withOpacity(0.75),
                          ),
                          child: const Icon(Icons.settings_rounded,
                              size: 30, color: _ink),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          height: 62,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.82),
                            borderRadius: BorderRadius.circular(31),
                          ),
                          child: Row(
                            children: <Widget>[
                              const Icon(Icons.menu_rounded,
                                  color: _sub, size: 26),
                              const SizedBox(width: 14),
                              Expanded(
                                child: TextField(
                                  controller: _controller,
                                  autofocus: widget.initialSiteKey != null,
                                  textInputAction: TextInputAction.search,
                                  style: const TextStyle(
                                      fontSize: 18, color: _ink),
                                  decoration: const InputDecoration(
                                    hintText: '搜索',
                                    hintStyle: TextStyle(
                                        fontSize: 18, color: _sub),
                                    border: InputBorder.none,
                                  ),
                                  onSubmitted: _submit,
                                ),
                              ),
                              if (_searched)
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _searched = false;
                                    _controller.clear();
                                  }),
                                  child: const Icon(Icons.close_rounded,
                                      color: _sub),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterPill(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.62),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(label, style: const TextStyle(fontSize: 17, color: _ink)),
            const SizedBox(width: 6),
            const Icon(Icons.keyboard_arrow_down_rounded,
                size: 20, color: _ink),
          ],
        ),
      ),
    );
  }

  Widget _board() {
    final history = UserLibrary.instance.history;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (_type != '剧集') _wideSection('电影', _filtered(_movies)),
        if (_type != '电影') _wideSection('电视剧', _filtered(_tvs)),
        if (history.isNotEmpty)
          _wideSection(
            '最近打开',
            history.map((e) => e.toVideoItem()).toList(),
            trailing: '清空',
          ),
      ],
    );
  }

  Widget _results() {
    final p = _progress;
    final entries = p?.entries ?? const <VideoItem>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Text(
            p == null
                ? '搜索中…'
                : p.finished
                    ? '已搜完 ${p.total} 个源 · 共 ${p.found} 条'
                    : '已匹配 ${p.searched}/${p.total} · 找到 ${p.found} 条',
            style: const TextStyle(fontSize: 15, color: _sub),
          ),
        ),
        const SizedBox(height: 18),
        if (entries.isEmpty && (p?.finished ?? false))
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Text('没有找到，换个关键词或先到资源库添加猫源',
                style: TextStyle(fontSize: 16, color: _ink)),
          )
        else
          for (final it in entries)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: _wideCard(it),
            ),
      ],
    );
  }

  Widget _wideSection(String title, List<VideoItem> items,
      {String? trailing}) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Row(
            children: <Widget>[
              Text(title,
                  style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                      color: _ink)),
              const SizedBox(width: 8),
              const Icon(Icons.swap_vert_rounded, size: 20, color: _ink),
              const Spacer(),
              if (trailing != null)
                Text(trailing,
                    style: const TextStyle(fontSize: 16, color: _sub)),
            ],
          ),
        ),
        SizedBox(
          height: 158,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            itemBuilder: (_, i) => Container(
              width: 318,
              margin: const EdgeInsets.only(right: 14),
              child: _wideCard(items[i]),
            ),
          ),
        ),
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _wideCard(VideoItem it) {
    final score = double.tryParse(_scoreOf(it)) ?? 0;
    String? siteName;
    for (final s in widget.store.sites) {
      if (s.key == it.siteKey) { siteName = s.fullName; break; }
    }
    return GestureDetector(
      onTap: () => _openDetail(context, widget.store, it),
      child: Container(
        height: 158,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.78),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Row(
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(width: 92, height: 130, child: _cover(it.pic)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(it.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: _ink)),
                  const SizedBox(height: 8),
                  Text(
                    <String>[
                      if (siteName != null && siteName.isNotEmpty) siteName,
                      if (it.year.isNotEmpty) it.year,
                      if (it.remarks.isNotEmpty) it.remarks,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, color: _sub),
                  ),
                  if (score > 0) ...<Widget>[
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        for (var i = 0; i < 5; i++)
                          Icon(
                            score / 2 >= i + 0.75
                                ? Icons.star_rounded
                                : score / 2 >= i + 0.25
                                    ? Icons.star_half_rounded
                                    : Icons.star_border_rounded,
                            size: 19,
                            color: const Color(0xFFFFB800),
                          ),
                        const SizedBox(width: 7),
                        Text(_scoreOf(it),
                            style: const TextStyle(
                                fontSize: 16, color: Color(0xFFFFB800))),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
