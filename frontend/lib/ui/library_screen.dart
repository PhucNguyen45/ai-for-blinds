import 'dart:async';

import 'package:flutter/material.dart';

import '../app_services.dart';
import '../library/library_data.dart';
import '../reader/reader_controller.dart';
import '../strings.dart';
import 'explore.dart';
import 'theme.dart';
import 'widgets.dart';

Color _bookColor(String key) => switch (key) {
  'ask' => AppTheme.ask,
  'guide' => AppTheme.guide,
  _ => AppTheme.lib,
};

/// Thư viện sách đã số hóa: lấy từ máy chủ của nhóm (`/v1/library`), mất mạng thì dùng bản đã lưu,
/// chưa từng tải được thì dùng sách mẫu trong app (xem `library/library_data.dart`).
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.services});
  final AppServices services;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final Future<LibraryData> _data = widget.services.library.load();
  LibraryData? _loaded;

  /// Cuốn đầu tiên đang hiện, khi sách nhiều hơn một màn hình.
  int _from = 0;
  ReaderController get _c => widget.services.controller;

  @override
  void initState() {
    super.initState();
    _data.then((d) {
      _loaded = d;
      if (mounted) _c.announce(_intro(d));
    });
  }

  /// "Thư viện. Có 3 cuốn sách. Sách lấy từ máy chủ của nhóm. Nút Quay lại ở mép dưới."
  static String _intro(LibraryData d) {
    if (d.books.isEmpty) return '${S.libraryEmpty} ${S.backAtBottom}';
    final origin = switch (d.origin) {
      LibraryOrigin.server => S.originServer,
      LibraryOrigin.cache => S.originCache,
      LibraryOrigin.sample => S.originSample,
    };
    return '${S.libraryCount(d.books.length)} $origin ${S.backAtBottom}';
  }

  String get _introNow => _loaded == null ? S.library : _intro(_loaded!);

  Future<void> _back() async {
    await _c.stopSpeaking();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _open(Book book) async {
    await _c.stopSpeaking();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookScreen(services: widget.services, book: book),
      ),
    );
    if (mounted) await _c.announce(_introNow);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ExploreScope(
        feedback: widget.services,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FutureBuilder<LibraryData>(
                  future: _data,
                  builder: (context, snap) => ScreenHeader(
                    title: S.library,
                    intro: _introNow,
                    badge: switch (snap.data?.origin) {
                      LibraryOrigin.server => S.badgeServer,
                      LibraryOrigin.cache => S.badgeCache,
                      LibraryOrigin.sample => S.sampleBadge,
                      null => null,
                    },
                    onIntro: () => _c.announce(_introNow),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: FutureBuilder<LibraryData>(
                    future: _data,
                    builder: (context, snap) {
                      final books = snap.data?.books ?? const <Book>[];
                      final note = switch (snap.data?.origin) {
                        LibraryOrigin.server => S.noteServer,
                        LibraryOrigin.cache => S.noteCache,
                        _ => S.libraryNote,
                      };
                      if (snap.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator(color: AppTheme.guide));
                      }
                      if (books.isEmpty) {
                        return const Center(
                          child: Text(S.libraryEmpty, style: TextStyle(fontSize: 20, color: AppTheme.mute)),
                        );
                      }
                      return LayoutBuilder(builder: (context, box) => _shelf(books, note, box.maxHeight));
                    },
                  ),
                ),
                BackBar(onActivate: _back),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Sách chia đều chỗ có sẵn, không cuộn (rê ngón tay là để dò nút). Không đủ chỗ thì hiện từng nhóm,
  /// hàng cuối là "Xem thêm sách", hết thì vòng lại từ đầu.
  Widget _shelf(List<Book> books, String note, double height) {
    const minRow = 96.0, maxRow = 150.0;
    final fit = (height / minRow).floor().clamp(2, 1 << 20);
    final paged = books.length > fit;
    final per = paged ? fit - 1 : books.length;
    final from = paged ? _from : 0;
    final shown = books.skip(from).take(per).toList();
    final row = (height / (paged ? fit : books.length)).clamp(0.0, maxRow);
    final next = from + per >= books.length ? 0 : from + per;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in shown)
          SizedBox(
            height: row,
            child: _BookCard(book: b, onOpen: () => _open(b)),
          ),
        if (paged)
          SizedBox(
            height: row,
            child: RowButton(
              title: S.moreBooks,
              subtitle: '${from + 1} đến ${from + shown.length} trên ${books.length}',
              spoken:
                  '${S.moreBooks}. Đang hiện cuốn ${from + 1} đến ${from + shown.length} '
                  'trên ${books.length}. ${S.changeHint}',
              icon: Icons.expand_more_rounded,
              accent: AppTheme.lib,
              onActivate: () {
                setState(() => _from = next);
                final last = (next + per).clamp(0, books.length);
                unawaited(_c.announce('Cuốn ${next + 1} đến $last trên ${books.length}.'));
              },
            ),
          ),
        // Ghi chú nguồn sách ở đáy phần trống; màn hình chật thì bị cắt bớt, không tràn.
        Expanded(
          child: ClipRect(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Text(
                  note,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, height: 1.4, color: AppTheme.mute),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Thẻ sách: bìa màu có biểu tượng, tên sách lớn, số trang.
class _BookCard extends StatelessWidget {
  const _BookCard({required this.book, required this.onOpen});
  final Book book;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final color = _bookColor(book.color);
    return ExploreTarget(
      label: book.title,
      spoken: '${book.title}. ${book.pages.length} trang. ${S.openHint}',
      onActivate: onOpen,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        child: Container(
          decoration: BoxDecoration(
            color: AppTheme.surfaceHigh,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(color: AppTheme.line, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 92,
                color: color,
                child: Stack(
                  children: [
                    Positioned(
                      left: 10,
                      top: 0,
                      bottom: 0,
                      child: Container(width: 3, color: AppTheme.ink.withValues(alpha: 0.18)),
                    ),
                    const Center(child: Icon(Icons.auto_stories_rounded, size: 40, color: AppTheme.ink)),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                  child: LayoutBuilder(
                    builder: (context, box) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: box.maxWidth,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              book.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 21,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.paper,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(book.subtitle, style: const TextStyle(fontSize: 15, color: AppTheme.mute)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(right: 10),
                child: Icon(Icons.chevron_right_rounded, size: 30, color: AppTheme.mute),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Đọc một cuốn sách: trang hiện tại ở giữa, ba nút Trang trước / Đọc trang / Trang sau, Quay lại ở mép dưới.
class BookScreen extends StatefulWidget {
  const BookScreen({super.key, required this.services, required this.book});
  final AppServices services;
  final Book book;

  static const readingId = 'book';

  @override
  State<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends State<BookScreen> {
  int _index = 0;
  ReaderController get _c => widget.services.controller;
  BookPage get _page => widget.book.pages[_index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _read(withTitle: true));
  }

  String _pageIntro() => 'Trang ${_page.number}. ${_page.title}.';

  Future<void> _read({bool withTitle = false}) => _c.readText(
    _page.text,
    id: BookScreen.readingId,
    intro: withTitle ? '${widget.book.title}. ${_pageIntro()}' : _pageIntro(),
  );

  Future<void> _go(int delta) async {
    final next = _index + delta;
    if (next < 0) return _c.announce(S.firstPage);
    if (next >= widget.book.pages.length) return _c.announce(S.lastPage);
    setState(() => _index = next);
    await _read();
  }

  Future<void> _back() async {
    await _c.stopSpeaking();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    return Scaffold(
      body: ExploreScope(
        feedback: widget.services,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ScreenHeader(
                  title: b.title,
                  intro: '${b.title}. ${_pageIntro()} Trang ${_index + 1} trên ${b.pages.length}.',
                  badge: '${_index + 1}/${b.pages.length}',
                  onIntro: () => _read(withTitle: true),
                ),
                Expanded(child: _pageTarget()),
                SizedBox(
                  height: 104,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _NavTile(
                          label: S.prevPage,
                          icon: Icons.chevron_left_rounded,
                          color: AppTheme.surfaceHigh,
                          onActivate: () => unawaited(_go(-1)),
                        ),
                      ),
                      Expanded(
                        child: _NavTile(
                          label: S.readPage,
                          icon: Icons.play_arrow_rounded,
                          color: AppTheme.guide,
                          onActivate: () => unawaited(_read()),
                        ),
                      ),
                      Expanded(
                        child: _NavTile(
                          label: S.nextPage,
                          icon: Icons.chevron_right_rounded,
                          color: AppTheme.surfaceHigh,
                          onActivate: () => unawaited(_go(1)),
                        ),
                      ),
                    ],
                  ),
                ),
                BackBar(onActivate: _back),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pageTarget() {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) => ExploreTarget(
        label: 'Trang ${_page.number}',
        spoken: '${_pageIntro()} Chạm hai lần để nghe.',
        onActivate: () => unawaited(_read()),
        builder: (context, focused) => FocusFrame(
          focused: focused,
          radius: 26,
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppTheme.line, width: 1.5),
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _bookColor(widget.book.color),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Trang ${_page.number}',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.mute),
                          ),
                          Text(
                            _page.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.paper),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1, color: AppTheme.line),
                ),
                Expanded(
                  child: ReadingText(
                    sentences: splitSentences(_page.text),
                    active: _c.readingId == BookScreen.readingId ? _c.sentenceIndex : -1,
                    fontSize: 21,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.label, required this.icon, required this.color, required this.onActivate});
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    final fg = color == AppTheme.guide ? AppTheme.ink : AppTheme.paper;
    return ExploreTarget(
      label: label,
      spoken: '$label. Chạm hai lần.',
      onActivate: onActivate,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        child: Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: color == AppTheme.guide ? null : Border.all(color: AppTheme.line, width: 1.5),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 34, color: fg),
                    Text(
                      label,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
