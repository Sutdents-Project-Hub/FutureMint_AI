import 'package:flutter/material.dart';

import 'tokens.dart';

/// Keeps focused content compact on smaller displays, while allowing primary
/// web destinations to use the complete area available beside the navigation
/// rail. Dialogs and authentication screens deliberately do not use this.
class ResponsivePageCanvas extends StatelessWidget {
  const ResponsivePageCanvas({
    super.key,
    required this.child,
    required this.compactMaxWidth,
  });

  final Widget child;
  final double compactMaxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final useWebCanvas =
          constraints.maxWidth >= FutureMintTokens.desktopCanvasBreakpoint;

      if (useWebCanvas) {
        return SizedBox(width: constraints.maxWidth, child: child);
      }

      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: compactMaxWidth),
          child: child,
        ),
      );
    },
  );
}

class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.color,
    this.padding,
    this.radius = FutureMintTokens.radiusMedium,
    this.borderColor,
    this.borderWidth = 0,
    this.elevated = false,
  });

  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Color? borderColor;
  final double borderWidth;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? scheme.surface,
        borderRadius: BorderRadius.circular(radius),
        border: borderWidth > 0
            ? Border.all(
                color: borderColor ?? scheme.outlineVariant,
                width: borderWidth,
              )
            : null,
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .08),
                  offset: const Offset(0, FutureMintTokens.space2),
                  blurRadius: FutureMintTokens.space5,
                ),
              ]
            : null,
      ),
      // List tiles and ink effects paint on the nearest Material. Without this
      // layer the card colour above would hide them.
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding ?? FutureMintTokens.cardPadding(context),
          child: child,
        ),
      ),
    );
  }
}

class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.kicker,
    required this.title,
    this.description,
    this.accent = FutureMintTokens.teal,
    this.trailing,
  });

  final String kicker;
  final String title;
  final String? description;
  final Color accent;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          kicker,
          style: theme.textTheme.labelLarge?.copyWith(
            color: FutureMintTokens.accentInk(context, accent),
            fontWeight: FontWeight.w700,
            letterSpacing: .2,
          ),
        ),
        const SizedBox(height: FutureMintTokens.space2),
        Text(
          title,
          // Phones use the lower bound of the 26–32 headline scale so
          // two-column headers keep short titles on fewer lines.
          style: MediaQuery.sizeOf(context).width < 440
              ? theme.textTheme.headlineMedium?.copyWith(fontSize: 26)
              : theme.textTheme.headlineMedium,
        ),
        if (description != null) ...[
          const SizedBox(height: FutureMintTokens.space2),
          Text(
            description!,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    if (trailing == null) return heading;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: FutureMintTokens.space4),
              trailing!,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: heading),
            const SizedBox(width: FutureMintTokens.space5),
            trailing!,
          ],
        );
      },
    );
  }
}

/// A page section on a quiet surface with an optional header row.
///
/// The title, the trailing text and the rows below share the card's padding.
/// With [onAction] the whole header is the touch target, so a small text link
/// never needs extra height that would push the content down.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.actionLabel,
    this.onAction,
    this.color,
    this.flushBody = false,
  }) : assert(trailing == null || actionLabel == null);

  final String? title;
  final Widget? trailing;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget child;
  final Color? color;

  /// Lets rows with their own padding (ListTile) run edge to edge.
  final bool flushBody;

  @override
  Widget build(BuildContext context) {
    final padding = FutureMintTokens.cardPadding(context);
    return SoftCard(
      color: color,
      padding: EdgeInsets.zero,
      borderWidth: 1,
      borderColor: color == null ? null : Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            SectionHeader(
              title: title!,
              trailing: trailing,
              actionLabel: actionLabel,
              onAction: onAction,
              padding: EdgeInsets.fromLTRB(
                padding.left,
                padding.top,
                padding.right,
                flushBody ? FutureMintTokens.space1 : FutureMintTokens.space3,
              ),
            ),
          Padding(
            padding: flushBody
                ? const EdgeInsets.only(bottom: FutureMintTokens.space2)
                : EdgeInsets.fromLTRB(
                    padding.left,
                    title == null ? padding.top : 0,
                    padding.right,
                    padding.bottom,
                  ),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Section title with an optional value or text link on the opposite edge.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.actionLabel,
    this.onAction,
    this.padding = EdgeInsets.zero,
  });

  final String title;
  final Widget? trailing;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Side by side, enlarged text squeezes the title into one-word lines.
    final stackTrailing =
        trailing != null && FutureMintTokens.largeText(context);
    final titleText = Semantics(
      header: true,
      child: Text(title, style: theme.textTheme.titleLarge),
    );
    final row = Padding(
      padding: padding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 28),
        child: Row(
          children: [
            Expanded(
              child: stackTrailing
                  ? Wrap(
                      spacing: FutureMintTokens.space3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [titleText, trailing!],
                    )
                  : titleText,
            ),
            if (trailing != null && !stackTrailing) ...[
              const SizedBox(width: FutureMintTokens.space3),
              trailing!,
            ],
            if (actionLabel != null) ...[
              const SizedBox(width: FutureMintTokens.space3),
              Text(
                actionLabel!,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              // The chevron glyph has 6px of empty space on its right side.
              Transform.translate(
                offset: const Offset(5, 0),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return onAction == null
        ? row
        : Semantics(
            button: true,
            child: InkWell(onTap: onAction, child: row),
          );
  }
}

/// Two buttons of equal width; stacked when large text would break the labels.
class ActionPair extends StatelessWidget {
  const ActionPair({super.key, required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => FutureMintTokens.largeText(context)
      ? Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            first,
            const SizedBox(height: FutureMintTokens.space2),
            second,
          ],
        )
      : Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: FutureMintTokens.cardGap),
            Expanded(child: second),
          ],
        );
}

/// An unread count on an icon. The number keeps its size so that large text
/// does not hide the icon; the button's tooltip carries the full wording.
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    label: Text('$count', textScaler: TextScaler.noScaling),
    child: child,
  );
}

/// Square tinted icon used by rows, shortcuts and empty states.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: FutureMintTokens.tint(context, color),
      borderRadius: BorderRadius.circular(size * .32),
    ),
    child: SizedBox.square(
      dimension: size,
      child: Icon(
        icon,
        size: size * .5,
        color: FutureMintTokens.isDark(context)
            ? Color.lerp(color, Colors.white, .35)
            : Color.lerp(color, FutureMintTokens.ink, .38),
      ),
    ),
  );
}

/// Rows grouped on one card, separated by inset hairlines like native settings.
class GroupedList extends StatelessWidget {
  const GroupedList({
    super.key,
    required this.children,
    this.title,
    this.footer,
    this.dividerIndent = FutureMintTokens.space4,
  });

  final String? title;
  final String? footer;
  final List<Widget> children;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(
              left: FutureMintTokens.space4,
              bottom: FutureMintTokens.space2,
            ),
            child: Semantics(
              header: true,
              child: Text(
                title!,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        SoftCard(
          padding: EdgeInsets.zero,
          borderWidth: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in children.indexed) ...[
                if (entry.$1 > 0) Divider(indent: dividerIndent),
                entry.$2,
              ],
            ],
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              FutureMintTokens.space4,
              FutureMintTokens.space2,
              FutureMintTokens.space4,
              0,
            ),
            child: Text(footer!, style: theme.textTheme.bodySmall),
          ),
      ],
    );
  }
}

/// Text link inside a card. Its label sits on the card's text edge instead of
/// being pushed in by the default button padding; the tap area stays 48dp.
class InlineLink extends StatelessWidget {
  const InlineLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.atEnd = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;

  /// The link closes a row, so its label ends on the card's text edge.
  final bool atEnd;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(48, 48),
      alignment: atEnd
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      foregroundColor: color,
    ),
    icon: icon == null ? null : Icon(icon),
    label: Text(label),
  );
}

enum NoticeTone { info, warning, error, success }

/// Inline message with one optional action. One line of title, one of detail.
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.title,
    this.message,
    this.icon,
    this.tone = NoticeTone.info,
    this.actionLabel,
    this.onAction,
    this.onClose,
  });

  final String title;
  final String? message;
  final IconData? icon;
  final NoticeTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (surface, accent, defaultIcon) = switch (tone) {
      NoticeTone.info => (
        FutureMintTokens.mintSoft,
        FutureMintTokens.brandInk(context),
        Icons.info_outline_rounded,
      ),
      NoticeTone.warning => (
        FutureMintTokens.sunSoft,
        FutureMintTokens.isDark(context)
            ? FutureMintTokens.sun
            : FutureMintTokens.amber,
        Icons.error_outline_rounded,
      ),
      NoticeTone.error => (
        FutureMintTokens.dangerSoft,
        FutureMintTokens.dangerInk(context),
        Icons.error_outline_rounded,
      ),
      NoticeTone.success => (
        FutureMintTokens.positiveSoft,
        FutureMintTokens.positiveInk(context),
        Icons.check_circle_outline_rounded,
      ),
    };
    final stacked = FutureMintTokens.largeText(context);
    final action = actionLabel == null
        ? null
        : stacked
        ? InlineLink(onPressed: onAction, label: actionLabel!, color: accent)
        : TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(foregroundColor: accent),
            child: Text(actionLabel!),
          );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (message != null) Text(message!, style: theme.textTheme.bodySmall),
        if (stacked && action != null) action,
      ],
    );
    return Semantics(
      container: true,
      liveRegion: tone == NoticeTone.error,
      child: SoftCard(
        color: FutureMintTokens.softSurface(context, surface),
        radius: FutureMintTokens.radiusControl,
        padding: EdgeInsets.fromLTRB(
          FutureMintTokens.space4,
          FutureMintTokens.space2,
          (action != null && !stacked) || onClose != null
              ? FutureMintTokens.space1
              : FutureMintTokens.space4,
          FutureMintTokens.space2,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Icon(icon ?? defaultIcon, size: 22, color: accent),
              const SizedBox(width: FutureMintTokens.space3),
              Expanded(child: copy),
              if (!stacked && action != null) action,
              if (onClose != null)
                IconButton(
                  tooltip: '關閉訊息',
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centred illustration, one sentence and one way forward.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.image,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? message;
  final String? image;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: FutureMintTokens.space5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (image != null) ...[
            Image.asset(
              image!,
              width: 128,
              height: 128,
              excludeFromSemantics: true,
            ),
            const SizedBox(height: FutureMintTokens.space4),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          if (message != null) ...[
            const SizedBox(height: FutureMintTokens.space2),
            LayoutBuilder(
              builder: (context, constraints) {
                final style = theme.textTheme.bodyMedium!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                );
                final width = constraints.maxWidth.clamp(0.0, 320.0);
                final painter = TextPainter(
                  text: TextSpan(text: message, style: style),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout(maxWidth: width);
                final lines = painter.computeLineMetrics();
                painter.dispose();
                // Leave room for a few more characters on a short final line.
                final em = MediaQuery.textScalerOf(
                  context,
                ).scale(style.fontSize!);
                final shortTail =
                    lines.length > 1 &&
                    lines.last.width <= em * 2.1 &&
                    width >= em * 8;
                return SizedBox(
                  width: shortTail ? width - em * 2 : width,
                  child: Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: style,
                  ),
                );
              },
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: FutureMintTokens.space5),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class BrandIcon extends StatelessWidget {
  const BrandIcon({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/brand_mark.webp',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}

/// A character looking over the top edge of [child].
///
/// The artwork has a straight cut where the body meets the edge and hands that
/// reach below it. The cut sits on the card's border and the hands are painted
/// over the card, so the character holds the edge instead of floating above it.
/// The tree keeps its shape when [show] changes, so fields inside [child] keep
/// their focus and text.
class PeekingArt extends StatelessWidget {
  /// Three friends for the sign-in card.
  const PeekingArt.welcome({
    super.key,
    this.width = 252,
    this.show = true,
    required this.child,
  }) : asset = 'assets/images/crew_welcome.webp',
       aspectRatio = 385 / 960,
       ledgeFraction = 356 / 385,
       alignEnd = false;

  /// The graduate on the learning path card.
  const PeekingArt.learning({
    super.key,
    this.width = 120,
    this.show = true,
    required this.child,
  }) : asset = 'assets/images/crew_learn_peek.webp',
       aspectRatio = 372 / 588,
       ledgeFraction = 321 / 372,
       alignEnd = true;

  final String asset;
  final double width;

  /// Height divided by width of the artwork.
  final double aspectRatio;

  /// Where the body ends, as a fraction of the artwork height.
  final double ledgeFraction;
  final bool alignEnd;
  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final height = width * aspectRatio;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Padding(
          // One pixel of overlap hides the seam between body and border.
          padding: EdgeInsets.only(top: show ? height * ledgeFraction - 1 : 0),
          child: child,
        ),
        if (show)
          Positioned(
            top: 0,
            left: alignEnd ? null : 0,
            right: alignEnd ? FutureMintTokens.cardPadding(context).right : 0,
            child: IgnorePointer(
              child: Center(
                heightFactor: 1,
                child: Image.asset(
                  asset,
                  key: const Key('peeking-art'),
                  width: width,
                  height: height,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fades the end of scrolling content into [color] above a pinned button, so a
/// card never looks chopped off by the button below it.
class BottomFade extends StatelessWidget {
  const BottomFade({
    super.key,
    this.show = true,
    this.color,
    required this.child,
  });

  /// Off keeps the same tree, so [child] never loses its state.
  final bool show;
  final Widget child;

  /// The surface behind the content; the page canvas when omitted.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final base = color ?? Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        if (show)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: FutureMintTokens.space5,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [base.withValues(alpha: 0), base],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
