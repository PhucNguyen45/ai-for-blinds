import 'dart:async';

import 'package:flutter/material.dart';

import '../app_services.dart';
import '../library/library_data.dart';
import '../reader/reader_controller.dart';
import '../strings.dart';
import 'explore.dart';
import 'theme.dart';
import 'widgets.dart';

/// Màu bìa sách. Không dùng xanh lá, để bìa tách hẳn khỏi đầu màn hình Thư viện.
Color _bookColor(String key) => switch (key) {
  'ask' => AppTheme.ask,
  'guide' => AppTheme.setup,
  _ => AppTheme.guide,
};

/// Số lớp trong tên sách ("Tiếng Việt 4, tập 1" → "4"), vẽ lớn trên bìa.
String? _grade(String title) => RegExp(r'(?<!tập )\b(1[0-2]|[1-9])\b', caseSensitive: false).stringMatch(title);

/// Tên in trên bìa: số lớp đứng cuối tên đã vẽ lớn bên cạnh thì không lặp lại ("Toán 3" → "Toán" và số 3).
/// App vẫn đọc đủ tên sách.
String _coverTitle(String title, String? grade) =>
    grade != null && title.endsWith(' $grade') ? title.substring(0, title.length - grade.length - 1) : title;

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
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FutureBuilder<LibraryData>(
                  future: _data,
                  builder: (context, snap) => ScreenHeader(
                    color: AppTheme.lib,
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
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 6),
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
    const minRow = 96.0, maxRow = 190.0;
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

/// Thẻ sách: cả thẻ là bìa màu, tên sách lớn, số lớp cỡ rất lớn bên phải, gáy sách bên trái.
class _BookCard extends StatelessWidget {
  const _BookCard({required this.book, required this.onOpen});
  final Book book;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final grade = _grade(book.title);
    return ExploreTarget(
      label: book.title,
      spoken: '${book.title}. ${book.pages.length} trang. ${S.openHint}',
      onActivate: onOpen,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        child: Container(
          decoration: BoxDecoration(
            color: _bookColor(book.color),
            borderRadius: BorderRadius.circular(AppTheme.radius),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(width: 14),
              Container(width: 4, color: AppTheme.ink),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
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
                              _coverTitle(book.title, grade),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 25,
                                height: 1.15,
                                letterSpacing: -0.4,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              book.subtitle,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.ink),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 96,
                child: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: FittedBox(
                    child: grade == null
                        ? const Icon(Icons.auto_stories_rounded, size: 64, color: AppTheme.ink)
                        : Text(
                            grade,
                            textScaler: TextScaler.noScaling,
                            style: const TextStyle(
                              fontSize: 120,
                              height: 1,
                              letterSpacing: -4,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ink,
                            ),
                          ),
                  ),
                ),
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
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ScreenHeader(
                  color: _bookColor(b.color),
                  title: b.title,
                  intro: '${b.title}. ${_pageIntro()} Trang ${_index + 1} trên ${b.pages.length}.',
                  badge: '${_index + 1}/${b.pages.length}',
                  onIntro: () => _read(withTitle: true),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 6),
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
            decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(26)),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Trang',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.mute),
                        ),
                        Text(
                          '${_page.number}',
                          style: TextStyle(
                            fontSize: 44,
                            height: 1,
                            letterSpacing: -1.5,
                            fontWeight: FontWeight.w800,
                            color: _bookColor(widget.book.color),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        _page.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 21,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.paper,
                        ),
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
                    fontSize: 23,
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
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppTheme.radius)),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 32, color: fg),
                    Text(
                      label.replaceFirst(' ', '\n'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 19, height: 1.1, fontWeight: FontWeight.w800, color: fg),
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
