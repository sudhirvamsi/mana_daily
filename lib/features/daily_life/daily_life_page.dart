import 'package:material_ui/material_ui.dart';

import '../home/tool_widgets.dart';
import '../home/tools.dart';

class DailyLifePage extends StatelessWidget {
  const DailyLifePage({super.key});

  @override
  Widget build(BuildContext context) => HubPage(
    group: ToolGroup.daily,
    subtitle: 'Notes, lists and reminders for your day',
    children: [
      PaperTile(tool: toolById('todo')!, wide: true),
      FlowGrid(
        children: [
          for (final t in toolsIn(ToolGroup.daily))
            if (t.id != 'todo') PaperTile(tool: t),
        ],
      ),
    ],
  );
}
