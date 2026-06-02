import 'package:flutter/material.dart';

class PaginationPage extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final int totalCount;

  final bool hasPrev;
  final bool hasNext;

  final bool isLoadingNext;

  final VoidCallback? onPrev;
  final VoidCallback? onNextReplace;
  final VoidCallback? onNextAppend;

  final EdgeInsetsGeometry padding;

  const PaginationPage({
    super.key,
    required this.currentPage,
    required this.totalPages,
    required this.totalCount,
    required this.hasPrev,
    required this.hasNext,
    required this.isLoadingNext,
    required this.onPrev,
    required this.onNextReplace,
    required this.onNextAppend,
    this.padding = const EdgeInsets.only(left: 12.0, right: 12.0, bottom: 16.0),
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isTight = width < 360;

    return Column(
      children: [
        const SizedBox(height: 12),
        Padding(
          padding: padding,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Total: $totalCount  •  Page $currentPage of $totalPages',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                  softWrap: false,
                  overflow: TextOverflow.clip,
                ),
                const SizedBox(width: 12),
                if (isTight) ...[
                  IconButton(
                    onPressed: (!hasPrev || isLoadingNext) ? null : onPrev,
                    icon: const Icon(Icons.chevron_left),
                    tooltip: 'Previous',
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: (!hasNext || isLoadingNext)
                        ? null
                        : onNextReplace,
                    icon: const Icon(Icons.chevron_right),
                    tooltip: 'Next',
                  ),
                ] else ...[
                  TextButton.icon(
                    onPressed: (!hasPrev || isLoadingNext) ? null : onPrev,
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Previous'),
                  ),
                  const SizedBox(width: 4),
                  TextButton.icon(
                    onPressed: (!hasNext || isLoadingNext)
                        ? null
                        : onNextReplace,
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('Next'),
                  ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: padding,
          child: SizedBox(
            width: 120,
            child: ElevatedButton(
              onPressed: (!hasNext) ? null : onNextAppend,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0097DA),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 16,
                ),
              ),
              child: const Text(
                'Load more',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
