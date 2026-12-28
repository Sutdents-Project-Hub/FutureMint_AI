import 'package:flutter/material.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';

/// Session screens precede the router and cannot show a back button or tabs.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.children, this.bottomAction});
  final List<Widget> children;
  final Widget? bottomAction;
  @override
  Widget build(BuildContext context) {
    final gutter = FutureMintTokens.pageGutter(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.symmetric(
                          vertical: FutureMintTokens.cardGap,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              key: const Key('auth-artwork-slot'),
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const MoneyBuddy(
                                  size: 40,
                                  color: FutureMintTokens.mint,
                                  excludeSemantics: true,
                                ),
                                const SizedBox(width: FutureMintTokens.space2),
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
                            const SizedBox(height: FutureMintTokens.cardGap),
                            Column(
                              key: const Key('auth-form-content'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: children,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (bottomAction != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: FutureMintTokens.cardGap,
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
