import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/diary_repository.dart';
import '../theme.dart';
import 'home_screen.dart';

class SearchScreen extends StatefulWidget {
  final String? initialTag;
  const SearchScreen({super.key, this.initialTag});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  String? _tag;
  bool _favOnly = false;

  @override
  void initState() {
    super.initState();
    _tag = widget.initialTag;
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<DiaryRepository>();
    final results = repo.search(_ctrl.text, tag: _tag, favoritesOnly: _favOnly);
    final tags = repo.tagCounts().entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: widget.initialTag == null,
          decoration: InputDecoration(
            hintText: '日記を検索',
            isDense: true,
            suffixIcon: _ctrl.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: () => setState(() => _ctrl.clear()),
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          IconButton(
            tooltip: 'お気に入りのみ',
            icon: Icon(_favOnly ? Icons.star_rounded : Icons.star_outline_rounded, color: _favOnly ? const Color(0xFFFFB300) : null),
            onPressed: () => setState(() => _favOnly = !_favOnly),
          ),
        ],
      ),
      body: Column(
        children: [
          if (tags.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final t in tags.take(30))
                    Padding(
                      padding: const EdgeInsets.only(right: 6, top: 6, bottom: 6),
                      child: FilterChip(
                        label: Text('#${t.key}'),
                        selected: _tag == t.key,
                        selectedColor: AppTheme.tagColor.withValues(alpha: 0.15),
                        checkmarkColor: AppTheme.tagColor,
                        labelStyle: TextStyle(color: _tag == t.key ? AppTheme.tagColor : const Color(0xFF555555), fontSize: 13),
                        side: BorderSide(color: _tag == t.key ? AppTheme.tagColor : const Color(0xFFDDDDDD)),
                        onSelected: (s) => setState(() => _tag = s ? t.key : null),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('${results.length}件', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ),
          ),
          const Divider(),
          Expanded(
            child: results.isEmpty
                ? const Center(child: Text('見つかりませんでした', style: TextStyle(color: Colors.grey)))
                : ListView.builder(
                    itemCount: results.length,
                    itemBuilder: (_, i) => EntryTile(entry: results[i]),
                  ),
          ),
        ],
      ),
    );
  }
}
