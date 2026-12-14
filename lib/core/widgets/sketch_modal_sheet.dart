import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Opens a full-width modal bottom sheet lifted by the bottom `SafeArea` inset
/// so its 90-degree bottom corners and border sit above iOS/Android system
/// bars and curved display corners while staying flush on desktop.
Future<T?> showSketchModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useSafeArea = true,
  bool showDragHandle = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: const RoundedRectangleBorder(),
    builder: (sheetContext) {
      final semantic = AppColors.of(sheetContext);
      final bottomSafe = MediaQuery.paddingOf(sheetContext).bottom;

      return Padding(
        padding: EdgeInsets.only(bottom: bottomSafe),
        child: Material(
          color: semantic.cardBg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadii.sheetTop,
            side: BorderSide(
              color: semantic.borderSketch,
              width: AppTheme.borderWidth,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: MediaQuery.removePadding(
            context: sheetContext,
            removeBottom: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showDragHandle)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Container(
                      width: 32,
                      height: 4,
                      decoration: BoxDecoration(
                        color: semantic.borderSubtle,
                        borderRadius: AppRadii.pillRadius,
                      ),
                    ),
                  ),
                Flexible(child: builder(sheetContext)),
              ],
            ),
          ),
        ),
      );
    },
  );
}
