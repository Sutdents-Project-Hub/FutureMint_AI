import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../design/soft_components.dart';
import '../design/tokens.dart';
import '../state/app_controller.dart';

/// The one page frame every screen uses.
///
/// * Tab roots (`root: true`) show a large title on the content gutter with
///   notification and settings shortcuts on the opposite gutter.
/// * Detail pages show a centred title with a back button; the empty space on
///   the other side keeps the title optically centred.
/// * [bottomAction] stays visible above the navigation bar and the keyboard.
class AppPage extends StatelessWidget {
  /// A scrolling page made of vertically stacked [children].
  const AppPage({
    super.key,
    required this.title,
    required List<Widget> this.children,
    this.root = false,
    this.titleWidget,
    this.actions = const [],
    this.bottomAction,
    this.onRefresh,
    this.maxWidth,
    this.scrollKey,
    this.scrollController,
  }) : body = null;

  /// A page that manages its own scrolling and gutters.
  const AppPage.body({
    super.key,
    required this.title,
    required Widget this.body,
    this.root = false,
    this.titleWidget,
    this.actions = const [],
    this.bottomAction,
  }) : children = null,
       onRefresh = null,
       maxWidth = null,
       scrollKey = null,
       scrollController = null;

  final String title;
  final Widget? titleWidget;
  final bool root;
  final List<Widget> actions;
  final List<Widget>? children;
  final Widget? body;
  final Widget? bottomAction;
  final Future<void> Function()? onRefresh;

  /// Hard cap for form-like pages. Lists and dashboards leave it null so they
  /// can use the full canvas beside the rail on wide screens.
  final double? maxWidth;
  final Key? scrollKey;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final gutter = FutureMintTokens.pageGutter(context);
    // IconButtons are 48dp with a 24dp glyph. Pulling them out by 12dp puts
    // the glyph itself on the gutter line.
    final iconInset = gutter - FutureMintTokens.space3;
    final wide =
        MediaQuery.sizeOf(context).width >= FutureMintTokens.railBreakpoint;
    final theme = Theme.of(context);
    final trailing = [
      ...actions,
      if (root && !wide) ...const [NotificationAction(), SettingsAction()],
    ];
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: !root,
        titleSpacing: root ? gutter : 0,
        leadingWidth: root ? null : 48 + iconInset,
        leading: root
            ? null
            : Padding(
                padding: EdgeInsets.only(left: iconInset),
                child: IconButton(
                  tooltip: '返回',
                  onPressed: () => popOrHome(context),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
        title: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child:
              // The rail already shows the brand on wide screens.
              (wide ? null : titleWidget) ??
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: root
                    ? theme.textTheme.headlineMedium?.copyWith(fontSize: 26)
                    : null,
              ),
        ),
        actions: [
          ...trailing,
          SizedBox(width: trailing.isEmpty ? gutter : iconInset),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppMessageBanner(),
            Expanded(
              child: BottomFade(
                show: bottomAction != null,
                child: body ?? _scrollBody(context, gutter),
              ),
            ),
            if (bottomAction != null) _BottomAction(child: bottomAction!),
          ],
        ),
      ),
    );
  }

  Widget _scrollBody(BuildContext context, double gutter) {
    Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children!,
    );
    content = maxWidth == null
        ? ResponsivePageCanvas(
            compactMaxWidth: FutureMintTokens.contentCanvas,
            child: content,
          )
        : Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth!),
              child: content,
            ),
          );
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final scroll = SingleChildScrollView(
      key: scrollKey,
      controller: scrollController,
      physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        gutter,
        FutureMintTokens.space2,
        gutter,
        FutureMintTokens.space6 + (bottomAction == null ? bottomInset : 0),
      ),
      child: content,
    );
    return onRefresh == null
        ? scroll
        : RefreshIndicator(onRefresh: onRefresh!, child: scroll);
  }
}

/// Goes back when there is somewhere to go back to; deep links return home.
void popOrHome(BuildContext context) {
  if (Navigator.of(context).canPop()) {
    Navigator.of(context).pop();
  } else {
    context.go('/');
  }
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gutter = FutureMintTokens.pageGutter(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            gutter,
            FutureMintTokens.space2,
            gutter,
            FutureMintTokens.space3,
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: FutureMintTokens.contentNarrow,
              ),
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class NotificationAction extends StatelessWidget {
  const NotificationAction({super.key});

  @override
  Widget build(BuildContext context) {
    final count =
        context.watch<AppController?>()?.insights?.notices.length ?? 0;
    return IconButton(
      tooltip: count > 0 ? '提醒，$count 則' : '提醒',
      onPressed: () => context.push('/notifications'),
      icon: CountBadge(
        count: count,
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}

class SettingsAction extends StatelessWidget {
  const SettingsAction({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: '設定',
    onPressed: () => context.push('/settings'),
    icon: const Icon(Icons.settings_outlined),
  );
}

/// Errors and one-off notices from [AppController]. It pushes content down
/// instead of covering it, and works on every page that uses [AppPage].
class AppMessageBanner extends StatelessWidget {
  const AppMessageBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController?>();
    final error = controller?.errorMessage;
    final message = error ?? controller?.noticeMessage;
    final gutter = FutureMintTokens.pageGutter(context);
    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      alignment: Alignment.topCenter,
      curve: Curves.easeOutCubic,
      child: message == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: EdgeInsets.fromLTRB(
                gutter,
                FutureMintTokens.space1,
                gutter,
                FutureMintTokens.space2,
              ),
              child: NoticeCard(
                title: message,
                tone: error == null ? NoticeTone.info : NoticeTone.error,
                onClose: controller!.clearMessages,
              ),
            ),
    );
  }
}
