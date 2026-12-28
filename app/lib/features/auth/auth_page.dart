import 'package:flutter/material.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';

/// Session screens precede the router and cannot show a back button or tabs.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.children,
    this.bottomAction,
    this.footer,
    this.artwork,
    this.welcome = false,
  });
  final List<Widget> children;
  final Widget? bottomAction;
  final Widget? footer;
  final String? artwork;
  final bool welcome;

  @override
  Widget build(BuildContext context) {
    final gutter = FutureMintTokens.pageGutter(context);
    final showWelcome =
        welcome &&
        MediaQuery.viewInsetsOf(context).bottom == 0 &&
        MediaQuery.sizeOf(context).height >= 640 &&
        MediaQuery.textScalerOf(context).scale(16) < 20.8;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Without a pinned button the page scrolls to the edge of the screen; with
    // one, the last card has to end above the fade.
    final scrollInset = bottomAction == null
        ? bottomInset
        : FutureMintTokens.space5;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: BottomFade(
                      show: bottomAction != null,
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: EdgeInsets.only(bottom: scrollInset),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight:
                                      constraints.maxHeight - scrollInset,
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: FutureMintTokens.space4,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const BrandIcon(size: 36),
                                          const SizedBox(
                                            width: FutureMintTokens.space2,
                                          ),
                                          Flexible(
                                            child: Text(
                                              'FutureMint AI',
                                              style: Theme.of(
                                                context,
                                              ).textTheme.titleLarge,
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        if (artwork != null) ...[
                                          Image.asset(
                                            artwork!,
                                            height: 112,
                                            width: 112,
                                            excludeFromSemantics: true,
                                          ),
                                          const SizedBox(
                                            height: FutureMintTokens.space4,
                                          ),
                                        ],
                                        Column(
                                          key: const Key('auth-form-content'),
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            PeekingArt.welcome(
                                              show: showWelcome,
                                              child: children.first,
                                            ),
                                            ...children.skip(1),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: FutureMintTokens.space4,
                                      ),
                                      child: footer,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                      ),
                    ),
                  ),
                  if (bottomAction != null)
                    Padding(
                      padding: EdgeInsets.only(
                        top: FutureMintTokens.space2,
                        bottom: FutureMintTokens.cardGap + bottomInset,
                      ),
                      child: bottomAction!,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
