import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';

/// StatefulWidget supaya controller teks tidak dibuat ulang
/// (dulu teks pencarian hilang setiap kali halaman di-rebuild).
class SearchScreen extends StatefulWidget {
  final PlayerController controller;
  final ValueChanged<String> onPlay;
  const SearchScreen({super.key, required this.controller, required this.onPlay});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    widget.onPlay(_text.text);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Pencarian Global",
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: TextField(
                controller: _text,
                style: const TextStyle(color: Colors.white),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Masukkan artis atau judul lagu...',
                  hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.4)),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search_rounded, color: archiveAccentColor),
                    onPressed: _submit,
                  ),
                ),
                onSubmitted: (_) => _submit(),
              ),
            ),
            const SizedBox(height: 30),
            ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) => widget.controller.isLoading
                  ? const Center(child: CircularProgressIndicator(color: archiveAccentColor))
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
