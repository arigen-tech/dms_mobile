import 'package:flutter/material.dart';
import '../../models/dashboard_model.dart';
import '../charts/document_chart.dart';

class GraphsDashboard extends StatelessWidget {
  const GraphsDashboard({
    super.key,
    required this.graphs,
    required this.onGraphTap,
  });

  final List<GraphData> graphs;
  final ValueChanged<GraphData> onGraphTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 800 ? 2 : 1;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: graphs.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: 350,
        ),
        itemBuilder: (context, index) {
          final graph = graphs[index];
          return Card(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Color(0xFFE3E7EC)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onGraphTap(graph),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE7F4FF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.insights_rounded,
                            size: 18,
                            color: Color(0xFF075B86),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            graph.title,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const Icon(
                          Icons.open_in_full_rounded,
                          size: 16,
                          color: Color(0xFF64748B),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(child: DocumentChart(data: graph, height: 230)),
                    const SizedBox(height: 8),
                    DocumentChartLegend(data: graph),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
