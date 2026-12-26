import 'dart:ui' show DisplayFeature, DisplayFeatureState;

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import 'common.dart';

/// Layout facts for phones, foldables and tablets.
class WindowInfo {
  const WindowInfo({required this.size, this.bookHinge, this.tableHinge});
  final Size size;

  /// Hinge running top to bottom while the device is half open, like a book.
  final Rect? bookHinge;

  /// Hinge running side to side while the device is half open, like a laptop.
  final Rect? tableHinge;

  factory WindowInfo.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    Rect? book, table;
    for (final DisplayFeature f in MediaQuery.displayFeaturesOf(context)) {
      // A flat fold needs no special layout; a physical gap or a bend does.
      if (f.state != DisplayFeatureState.postureHalfOpened && f.bounds.shortestSide == 0) continue;
      if (f.bounds.height >= size.height && f.bounds.left > 0) book = f.bounds;
      if (f.bounds.width >= size.width && f.bounds.top > 0) table = f.bounds;
    }
    return WindowInfo(size: size, bookHinge: book, tableHinge: table);
  }

  /// Side rail instead of a bottom bar.
  bool get useRail => size.width >= 600;

  /// Room for a list and an open tool next to each other.
  bool get canSplit => size.width >= 720 || (size.width >= 600 && bookHinge != null);
}

/// Lets tab pages open screens in the shell's detail area. It sits only above
/// the tabs, so a screen that is already in the detail area just pushes on top.
class DetailPane extends InheritedWidget {
  const DetailPane({super.key, required this.open, required this.selectTab, required super.child});
  final Future<void> Function(WidgetBuilder builder, Rect? origin) open;

  /// Switches the bottom tab.
  final ValueChanged<int> selectTab;

  static DetailPane of(BuildContext context) => context.getInheritedWidgetOfExactType<DetailPane>()!;

  @override
  bool updateShouldNotify(DetailPane old) => false;
}

/// Opens a screen where it belongs on this device: full screen on a phone,
/// beside the list on an unfolded one.
Future<void> openPage(BuildContext context, WidgetBuilder builder, {Rect? origin}) {
  final pane = context.getInheritedWidgetOfExactType<DetailPane>();
  return pane != null ? pane.open(builder, origin) : Navigator.push(context, RevealRoute<void>(origin: origin, builder: builder));
}

/// A scrolling page whose headline part moves above the hinge when the device
/// stands half open on a table, leaving the controls flat below it.
/// Use directly as the body of an [AppPage].
class TabletopList extends StatelessWidget {
  const TabletopList({super.key, required this.headline, required this.children, this.headlineLast = false});
  final Widget headline;
  final List<Widget> children;

  /// Where the headline goes in the ordinary single-column layout.
  final bool headlineLast;

  @override
  Widget build(BuildContext context) {
    final hinge = WindowInfo.of(context).tableHinge;
    final top = MediaQueryData.fromView(View.of(context)).padding.top + kToolbarHeight;
    // Both parts keep their place in the tree, so folding never clears a form.
    final split = hinge != null && hinge.top - top > 160;
    return LayoutBuilder(
      builder: (context, c) => Column(
        children: [
          SizedBox(
            height: split ? hinge.top - top : 0,
            child: split
                ? Center(
                    child: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 16), child: headline),
                  )
                : null,
          ),
          SizedBox(height: split ? hinge.height : 0),
          Expanded(
            child: ListView(
              padding: pagePadding,
              children: [
                if (!split && !headlineLast) headline,
                KeyedSubtree(
                  key: const ValueKey('content'),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
                if (!split && headlineLast) headline,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
