import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/native_tab_bar_overlay.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_navigation_bar.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

/// Bottom navigation of the v5 shell: home, bookmarks, chatbot, write and
/// profile.
///
/// [selectedIndex] and [onDestinationSelected] count the shell's three pages
/// only: home 0, bookmarks 1, profile 2. Chatbot and write are actions. They
/// call their callback and never become selected.
///
/// On iOS 26 this is the native Liquid Glass bar drawn by UIKit through
/// [NativeTabBarOverlay], with the design's icons as template images
/// (`ios/Runner/Assets.xcassets/V5Tab*`). Everywhere else it is the
/// design's floating white pill.
class V5NavigationBar extends StatelessWidget {
  const V5NavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.onChatbotPressed,
    required this.onWritePressed,
    required this.obscured,
    this.forceFlutter = false,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onChatbotPressed;
  final VoidCallback onWritePressed;

  /// Something covers the bar. The native bar is drawn above all Flutter
  /// content, so it slides off screen; the Flutter bar needs nothing.
  final bool obscured;

  /// Always render the Flutter floating pill, even on iOS 26. Used for
  /// scaled in-app previews such as the v5 experience prompt sheet.
  final bool forceFlutter;

  /// Replaces the platform check in tests.
  @visibleForTesting
  static bool? debugIsNative;

  /// Whether the iOS 26 native bar is in use.
  static bool get isNative => debugIsNative ?? ZiggleNavigationBar.isNative;

  void _onTap(_Slot slot) => switch (slot.target) {
    _Page(:final index) => onDestinationSelected(index),
    _Action.chatbot => onChatbotPressed(),
    _Action.write => onWritePressed(),
  };

  @override
  Widget build(BuildContext context) {
    final selected = _Slot.showing(selectedIndex);
    if (isNative && !forceFlutter) {
      return MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(platformBrightness: Brightness.light),
        child: NativeTabBarOverlay(
          destinations: [
            for (final slot in _Slot.values)
              NativeTabDestination.asset(
                label: slot.label(context.t),
                image: slot.iosImage,
                selectedImage: slot.iosSelectedImage,
                isAction: slot.target is _Action,
              ),
          ],
          selectedIndex: selected.index,
          onTap: (index) => _onTap(_Slot.values[index]),
          tint: V5.gray900,
          unselectedItemTint: V5.gray900,
          obscured: obscured,
        ),
      );
    }
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(25, 16, 25, 17),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xffffffff),
          border: Border.all(color: V5.gray200),
          borderRadius: BorderRadius.circular(100),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              offset: Offset(0, 4),
              blurRadius: 16,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              for (final slot in _Slot.values)
                Expanded(
                  child: _Tab(
                    slot: slot,
                    selected: slot == selected,
                    onPressed: () => _onTap(slot),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What tapping a slot does.
sealed class _Target {
  const _Target();
}

/// Shows the shell page at [index]. The slot is selected while it shows.
final class _Page extends _Target {
  const _Page(this.index);

  final int index;
}

/// Runs a callback. The slot never becomes selected.
enum _Action implements _Target { chatbot, write }

/// The bar's slots, in order.
enum _Slot {
  home(_Page(0), iosImage: 'V5TabHome', iosSelectedImage: 'V5TabHomeFilled'),
  bookmarks(
    _Page(1),
    iosImage: 'V5TabBookmark',
    iosSelectedImage: 'V5TabBookmarkFilled',
  ),
  chatbot(_Action.chatbot, iosImage: 'V5TabChat'),
  write(_Action.write, iosImage: 'V5TabWrite'),
  profile(_Page(2), iosImage: 'V5TabProfile');

  const _Slot(this.target, {required this.iosImage, String? iosSelectedImage})
    : iosSelectedImage = iosSelectedImage ?? iosImage;

  final _Target target;

  /// Image set names in the iOS asset catalog.
  final String iosImage;
  final String iosSelectedImage;

  static _Slot showing(int page) => values.firstWhere(
    (slot) => switch (slot.target) {
      _Page(:final index) => index == page,
      _Action() => false,
    },
  );

  String label(Translations t) => switch (this) {
    home => t.navigation.home,
    bookmarks => t.v5.bookmarks,
    chatbot => t.v5.chatbot,
    write => t.v5.write,
    profile => t.navigation.profile,
  };

  SvgGenImage get icon => switch (this) {
    home => Assets.icons.v5.home,
    bookmarks => Assets.icons.v5.bookmarks,
    chatbot => Assets.icons.v5.chat,
    write => Assets.icons.v5.write,
    profile => Assets.icons.v5.profile,
  };

  /// Action slots are never selected, so they have no selected icon.
  SvgGenImage get selectedIcon => switch (this) {
    home => Assets.icons.v5.homeSelected,
    bookmarks => Assets.icons.v5.bookmarksSelected,
    chatbot || write => icon,
    profile => Assets.icons.v5.profileSelected,
  };
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.slot,
    required this.selected,
    required this.onPressed,
  });

  final _Slot slot;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: slot.target is _Page ? selected : null,
        child: ZigglePressable(
          onPressed: onPressed,
          behavior: HitTestBehavior.opaque,
          haptic: false,
          decoration: BoxDecoration(
            color: selected ? V5.gray100 : null,
            borderRadius: BorderRadius.circular(100),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // A 28 pt frame: 24 pt glyphs sit inside it, the chatbot
                // glyph fills it.
                SizedBox.square(
                  dimension: 28,
                  child: Center(
                    child: (selected ? slot.selectedIcon : slot.icon).svg(),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  slot.label(context.t),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: 11,
                    letterSpacing: -0.11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? V5.gray900 : V5.gray500,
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
