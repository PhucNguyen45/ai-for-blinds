import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator, CupertinoIcons;
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../library/library_data.dart';
import '../reader/reader_controller.dart';
import '../strings.dart';
import 'explore.dart';
import 'theme.dart';
import 'widgets.dart';

/// Màu bìa sách: trên sáng, dưới đậm. Chữ trên bìa chỉ nằm ở phần đậm.
List<Color> _cover(String key) => switch (key) {
  'ask' => const [Color(0xFF3F8CFF), Color(0xFF12358F)],
  'guide' => const [Color(0xFFFF9A3D), Color(0xFF9C2F0B)],
  _ => const [Color(0xFF2FB98A), Color(0xFF07503F)],
};

/// Số lớp trong tên sách ("Tiếng Việt 4, tập 1" → "4"), vẽ lớn trên bìa.
String? _grade(String title) => RegExp(r'(?<!tập )\b(1[0-2]|[1-9])\b', caseSensitive: false).stringMatch(title);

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
        child: FutureBuilder<LibraryData>(
          future: _data,
          builder: (context, snap) => ChildScreen(
            children: [
              ScreenHeader(
                title: S.library,
                intro: _introNow,
                note: switch (snap.data?.origin) {
                  LibraryOrigin.server => S.badgeServer,
                  LibraryOrigin.cache => S.badgeCache,
                  LibraryOrigin.sample => S.sampleBadge,
                  null => null,
                },
                onIntro: () => _c.announce(_introNow),
              ),
              const SizedBox(height: 4),
              Expanded(child: _body(snap)),
              BackBar(onActivate: _back),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(AsyncSnapshot<LibraryData> snap) {
    if (snap.connectionState != ConnectionState.done) {
      return const Center(child: CupertinoActivityIndicator(radius: 16, color: AppTheme.paper));
    }
    final books = snap.data?.books ?? const <Book>[];
    if (books.isEmpty) {
      return const Center(
        child: Text(S.libraryEmpty, style: TextStyle(fontSize: 20, color: AppTheme.mute)),
      );
    }
    final note = switch (snap.data?.origin) {
      LibraryOrigin.server => S.noteServer,
      LibraryOrigin.cache => S.noteCache,
      _ => S.libraryNote,
    };
    return LayoutBuilder(builder: (context, box) => _shelf(books, note, box.maxHeight));
  }

  /// Sách chia đều chỗ có sẵn, không cuộn (rê ngón tay là để dò nút). Không đủ chỗ thì hiện từng nhóm,
  /// hàng cuối là "Xem thêm sách", hết thì vòng lại từ đầu.
  Widget _shelf(List<Book> books, String note, double height) {
    const minRow = 96.0, maxRow = 176.0;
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
              icon: CupertinoIcons.chevron_down,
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

/// Bìa sách vẽ sẵn: màu chuyển, gáy sáng, số lớp lớn. Cao bao nhiêu thì rộng bằng ba phần tư.
class _Cover extends StatelessWidget {
  const _Cover({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final grade = _grade(book.title);
    return AspectRatio(
      aspectRatio: 0.74,
      child: LayoutBuilder(
        builder: (context, box) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.horizontal(
              left: const Radius.circular(5),
              right: Radius.circular(box.maxHeight * 0.09),
            ),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: _cover(book.color)),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Vệt sáng và vệt tối dọc gáy sách.
              const Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: 0.14,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        stops: [0, 0.35, 0.75, 1],
                        colors: [Color(0x00FFFFFF), Color(0x59FFFFFF), Color(0x40000000), Color(0x00000000)],
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: const Alignment(0.35, 0.55),
                child: grade == null
                    ? Icon(CupertinoIcons.book_fill, size: box.maxHeight * 0.36, color: Colors.white)
                    : Text(
                        grade,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontFamily: AppTheme.display,
                          fontSize: box.maxHeight * 0.58,
                          height: 1,
                          letterSpacing: -2,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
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

/// Một cuốn trên kệ: bìa bên trái, tên và thông tin bên phải.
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
        radius: 26,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Row(
            children: [
              _Cover(book: book),
              const SizedBox(width: 20),
              Expanded(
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
                            // Số lớp đi liền chữ cuối, không rớt một mình xuống dòng.
                            grade == null ? book.title : book.title.replaceFirst(' $grade', '\u00A0$grade'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTheme.display,
                              fontSize: 23,
                              height: 1.25,
                              letterSpacing: -0.4,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.paper,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            book.subtitle,
                            style: const TextStyle(fontSize: 16, letterSpacing: -0.2, color: AppTheme.mute),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(CupertinoIcons.chevron_right, size: 20, color: Color(0xFF8E8E93)),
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
        child: ChildScreen(
          background: AmbientBackground(color: _cover(b.color).first),
          children: [
            ScreenHeader(
              title: b.title,
              intro: '${b.title}. ${_pageIntro()} Trang ${_index + 1} trên ${b.pages.length}.',
              onIntro: () => _read(withTitle: true),
              trailing: SizedBox(height: 62, child: _Cover(book: b)),
            ),
            Expanded(child: _pageTarget()),
            _progress(b.pages.length),
            SizedBox(
              height: 100,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _NavTile(
                      label: S.prevPage,
                      icon: CupertinoIcons.backward_fill,
                      enabled: _index > 0,
                      onActivate: () => unawaited(_go(-1)),
                    ),
                  ),
                  Expanded(
                    child: _NavTile(
                      label: S.readPage,
                      icon: CupertinoIcons.play_fill,
                      main: true,
                      onActivate: () => unawaited(_read()),
                    ),
                  ),
                  Expanded(
                    child: _NavTile(
                      label: S.nextPage,
                      icon: CupertinoIcons.forward_fill,
                      enabled: _index < b.pages.length - 1,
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
    );
  }

  /// Đang ở trang nào của sách: vạch tiến độ và hai con số, như trình nghe nhạc.
  Widget _progress(int total) {
    const style = TextStyle(
      fontSize: 15,
      color: AppTheme.mute,
      fontWeight: FontWeight.w500,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (_index + 1) / total,
              minHeight: 7,
              color: AppTheme.paper,
              backgroundColor: const Color(0x47FFFFFF),
            ),
          ),
          const SizedBox(height: 7),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Trang ${_page.number}', style: style),
              Text('${_index + 1}/$total', style: style),
            ],
          ),
        ],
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
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _page.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    height: 1.35,
                    letterSpacing: -0.3,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.mute,
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ReadingText(
                    sentences: splitSentences(_page.text),
                    active: _c.readingId == BookScreen.readingId ? _c.sentenceIndex : -1,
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

/// Nút điều khiển kiểu trình nghe nhạc. [main]: nút đọc, vòng tròn trắng. Hết trang thì biểu tượng mờ đi.
class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.label,
    required this.icon,
    required this.onActivate,
    this.main = false,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final bool main;
  final bool enabled;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) => ExploreTarget(
    label: label,
    spoken: '$label. Chạm hai lần.',
    onActivate: onActivate,
    builder: (context, focused) => FocusFrame(
      focused: focused,
      child: main
          ? Center(
              child: Container(
                width: 78,
                height: 78,
                decoration: const ShapeDecoration(color: AppTheme.paper, shape: CircleBorder()),
                padding: const EdgeInsets.only(left: 5),
                child: Icon(icon, size: 38, color: AppTheme.ink),
              ),
            )
          : Icon(icon, size: 42, color: enabled ? AppTheme.paper : const Color(0xFF77777D)),
    ),
  );
}
