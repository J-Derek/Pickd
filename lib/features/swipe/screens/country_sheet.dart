import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/widgets/state_message.dart';

/// Picks the country for streaming services. Closes with its (code, name).
class CountrySheet extends StatefulWidget {
  final String selected;

  const CountrySheet({super.key, required this.selected});

  @override
  State<CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<CountrySheet> {
  late Future<List<(String, String)>?> _countries =
      TmdbService.getWatchRegions();
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
            child: Text('Your country', style: AppTheme.title(30)),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: FutureBuilder(
              future: _countries,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                      child:
                          CircularProgressIndicator(semanticsLabel: 'Loading'));
                }
                final countries = snapshot.data;
                if (countries == null) {
                  return StateMessage(
                    title: 'Countries did not load',
                    message: 'Check your connection and try again.',
                    actionLabel: 'Try again',
                    onAction: () => setState(() {
                      _countries = TmdbService.getWatchRegions();
                    }),
                  );
                }
                return _list(countries);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(List<(String, String)> countries) {
    final height = MediaQuery.textScalerOf(context).scale(54);
    final index = countries.indexWhere((c) => c.$1 == widget.selected);
    return ListView.builder(
      // Opens at the current country, one row down so the list reads as a list.
      controller: _scroll ??= ScrollController(
          initialScrollOffset: index < 1 ? 0 : (index - 1) * height),
      itemExtent: height,
      itemCount: countries.length,
      itemBuilder: (context, i) {
        final selected = i == index;
        return ListTile(
          title: Text(countries[i].$2,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          selected: selected,
          trailing: selected
              ? const Icon(LucideIcons.check, size: 20, color: AppTheme.pick)
              : null,
          onTap: () => Navigator.of(context).pop(countries[i]),
        );
      },
    );
  }
}
