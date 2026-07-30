import 'dart:convert';
import 'dart:math'; 
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:palette_generator/palette_generator.dart';

// ==========================================
// KONFIGURASI SERVER GLOBAL
// ==========================================
const String serverUrl = "https://superstev-music.hf.space";
const String apiKey = "stevendavid123";
const Color archiveAccentColor = Color(0xFF00E5FF);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.ryanheise.bg_demo.channel.audio',
    androidNotificationChannelName: 'ArchiveMusic Playback',
    androidNotificationOngoing: true,
  );
  runApp(const ArchiveMusicApp());
}

class ArchiveMusicApp extends StatelessWidget {
  const ArchiveMusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ArchiveMusic',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A0A0A),
        fontFamily: 'Roboto',
      ),
      home: const MainWrapper(),
    );
  }
}

class MainWrapper extends StatefulWidget {
  const MainWrapper({super.key});

  @override
  State<MainWrapper> createState() => _MainWrapperState();
}

class _MainWrapperState extends State<MainWrapper> {
  int _currentIndex = 0;
  final AudioPlayer _audioPlayer = AudioPlayer();
  final ConcatenatingAudioSource _playlist = ConcatenatingAudioSource(children: []);

  bool _isLoading = false;
  String _currentTitle = "ArchiveMusic";
  String _currentArtist = "Pilih lagu untuk memulai";
  String _albumArtUrl = "https://ui-avatars.com/api/?name=A+M&background=00E5FF&color=fff&size=512";
  Color _dominantColor = archiveAccentColor;

  List<String> _favoriteSongs = [];
  bool _isFavorite = false;

  @override
  void initState() {
    super.initState();
    _initAudioPlayer();
    _loadFavorites();
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _favoriteSongs = prefs.getStringList('liked_songs') ?? [];
    });
  }

  void _checkIfFavorite() {
    setState(() {
      _isFavorite = _favoriteSongs.contains(_currentTitle);
    });
  }

  Future<void> _toggleFavorite() async {
    if (_currentTitle == "ArchiveMusic") return;
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      if (_isFavorite) {
        _favoriteSongs.remove(_currentTitle);
        _isFavorite = false;
      } else {
        _favoriteSongs.add(_currentTitle);
        _isFavorite = true;
      }
    });
    await prefs.setStringList('liked_songs', _favoriteSongs);
  }

  Future<void> _removeFavoriteFromLibrary(String songTitle) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _favoriteSongs.remove(songTitle);
      if (_currentTitle == songTitle) _isFavorite = false;
    });
    await prefs.setStringList('liked_songs', _favoriteSongs);
  }

  Future<void> _initAudioPlayer() async {
    await _audioPlayer.setAudioSource(_playlist);
    _audioPlayer.sequenceStateStream.listen((sequenceState) {
      if (sequenceState == null) return;
      final currentItem = sequenceState.currentSource;
      if (currentItem != null && currentItem.tag is MediaItem) {
        final mediaItem = currentItem.tag as MediaItem;
        setState(() {
          _currentTitle = mediaItem.title;
          _currentArtist = mediaItem.artist ?? "Unknown";
          _albumArtUrl = mediaItem.artUri?.toString() ?? _albumArtUrl;
          _checkIfFavorite();
        });
        _updatePalette(_albumArtUrl);
      }
    });
  }

  Future<void> _updatePalette(String imageUrl) async {
    try {
      final PaletteGenerator paletteGenerator = await PaletteGenerator.fromImageProvider(NetworkImage(imageUrl));
      setState(() => _dominantColor = paletteGenerator.dominantColor?.color ?? archiveAccentColor);
    } catch (e) {
      setState(() => _dominantColor = archiveAccentColor);
    }
  }

  Future<String> _fetchRealAlbumArt(String title, String artist) async {
    try {
      String cleanTitle = title.replaceAll(RegExp(r'\[.*?\]|\(.*?\)|Remix|Audio|Official|Lyrics'), '').trim();
      final url = Uri.parse('https://itunes.apple.com/search?term=${Uri.encodeComponent("$cleanTitle $artist")}&entity=song&limit=1');
      final response = await http.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['results'] != null && data['results'].length > 0) {
          String imgUrl = data['results'][0]['artworkUrl100'];
          return imgUrl.replaceAll('100x100bb', '512x512bb');
        }
      }
    } catch (e) {}
    return "https://ui-avatars.com/api/?name=${Uri.encodeComponent(title)}&background=000&color=00E5FF&size=512";
  }

  Future<void> _searchAndPlay(String query) async {
    if (query.isEmpty) return;
    setState(() => _isLoading = true);
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Memproses dari server..."), backgroundColor: archiveAccentColor, duration: Duration(seconds: 3))
    );

    try {
      final url = Uri.parse('$serverUrl/search_and_play?query=${Uri.encodeComponent(query)}');
      final response = await http.get(url, headers: {"X-API-KEY": apiKey}).timeout(const Duration(seconds: 90));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'success') {
          final title = data['title'];
          final artist = data['artist'];
          final streamUrl = data['stream_url'];
          
          // PENTING: Mengambil headers dari backend untuk disisipkan ke pemutar audio
          final streamHeaders = Map<String, String>.from(data['headers'] ?? {});
          
          final realArtUrl = await _fetchRealAlbumArt(title, artist);

          final audioSource = AudioSource.uri(
            Uri.parse(streamUrl),
            headers: streamHeaders, // Mencegah pemutusan koneksi di tengah jalan
            tag: MediaItem(id: streamUrl, album: "ArchiveMusic", title: title, artist: artist, artUri: Uri.parse(realArtUrl)),
          );

          await _playlist.add(audioSource);
          await _audioPlayer.seek(Duration.zero, index: _playlist.length - 1);
          _audioPlayer.play();
        } else {
          _showError("Gagal dari server: ${data['message']}");
        }
      } else {
        _showError("Server Error (Kode ${response.statusCode})");
      }
    } catch (e) {
      _showError("ERROR ASLI JARINGAN: $e");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.redAccent, duration: const Duration(seconds: 5)));
  }

  void _openFullPlayer() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => FullPlayerScreen(
        audioPlayer: _audioPlayer,
        title: _currentTitle,
        artist: _currentArtist,
        albumArtUrl: _albumArtUrl,
        dominantColor: _dominantColor,
        isFavorite: _isFavorite,
        onFavoriteToggle: _toggleFavorite,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      HomePage(onPlay: _searchAndPlay),
      SearchPage(onPlay: _searchAndPlay, isLoading: _isLoading),
      LibraryPage(
        onPlay: _searchAndPlay,
        favoriteSongs: _favoriteSongs,
        onRemoveFavorite: _removeFavoriteFromLibrary,
      ),
    ];

    return Scaffold(
      body: Stack(
        children: [
          pages[_currentIndex],
          
          if (_audioPlayer.processingState != ProcessingState.idle)
            Positioned(
              bottom: 0, left: 0, right: 0,
              child: GestureDetector(
                onTap: _openFullPlayer,
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [_dominantColor.withOpacity(0.8), Colors.black87], begin: Alignment.centerLeft, end: Alignment.centerRight),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(color: _dominantColor.withOpacity(0.3), blurRadius: 10, spreadRadius: 2, offset: const Offset(0, 4))],
                    border: Border.all(color: Colors.white24, width: 0.5),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.network(_albumArtUrl, width: 45, height: 45, fit: BoxFit.cover)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_currentTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                            Text(_currentArtist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),
                          ],
                        ),
                      ),
                      StreamBuilder<bool>(
                        stream: _audioPlayer.playingStream,
                        builder: (context, snapshot) {
                          final isPlaying = snapshot.data ?? false;
                          return IconButton(
                            icon: Icon(isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 28),
                            onPressed: () => isPlaying ? _audioPlayer.pause() : _audioPlayer.play(),
                          );
                        },
                      )
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: Colors.black, selectedItemColor: archiveAccentColor, unselectedItemColor: Colors.white54,
        currentIndex: _currentIndex, onTap: (index) => setState(() => _currentIndex = index),
        type: BottomNavigationBarType.fixed, elevation: 10,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_filled), label: 'Beranda'),
          BottomNavigationBarItem(icon: Icon(Icons.search_rounded), label: 'Cari'),
          BottomNavigationBarItem(icon: Icon(Icons.library_music), label: 'Koleksi'),
        ],
      ),
    );
  }
}

// ==========================================
// HALAMAN 1: BERANDA
// ==========================================
class HomePage extends StatefulWidget {
  final Function(String) onPlay;
  const HomePage({super.key, required this.onPlay});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<Map<String, String>> _songPool = [
    {"title": "Ariana Grande - bye (Altare Remix)", "query": "Ariana Grande bye Altare Remix"},
    {"title": "Alan Walker - Spectre", "query": "Alan Walker Spectre NCS"},
    {"title": "Coldplay - Yellow", "query": "Coldplay Yellow audio"},
    {"title": "Maroon 5 - Sugar", "query": "Maroon 5 Sugar audio"},
    {"title": "Imagine Dragons - Believer", "query": "Imagine Dragons Believer audio"},
    {"title": "Blackpink - How You Like That", "query": "Blackpink How You Like That audio"},
  ];
  List<Map<String, String>> _dailyRecommendations = [];

  @override
  void initState() {
    super.initState();
    _generateDailyMix();
  }

  void _generateDailyMix() {
    List<Map<String, String>> shuffledList = List.from(_songPool);
    shuffledList.shuffle(Random());
    setState(() => _dailyRecommendations = shuffledList.take(4).toList());
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.graphic_eq_rounded, color: archiveAccentColor, size: 28),
                    SizedBox(width: 8),
                    Text("Archive", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                    Text("Music", style: TextStyle(fontSize: 24, fontWeight: FontWeight.w300, color: archiveAccentColor)),
                  ],
                ),
                IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white70), onPressed: _generateDailyMix)
              ],
            ),
            const SizedBox(height: 25),
            const Text("Rekomendasi Untukmu Hari Ini:", style: TextStyle(fontSize: 16, color: Colors.white70, fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: _dailyRecommendations.length,
                itemBuilder: (context, index) {
                  final song = _dailyRecommendations[index];
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 4.0),
                    leading: const Icon(Icons.play_circle_fill_rounded, color: archiveAccentColor, size: 40),
                    title: Text(song["title"]!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
                    subtitle: const Text("Ketuk untuk memutar dari server", style: TextStyle(color: Colors.white30, fontSize: 12)),
                    onTap: () => widget.onPlay(song["query"]!),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// HALAMAN 2: PENCARIAN
// ==========================================
class SearchPage extends StatelessWidget {
  final Function(String) onPlay;
  final bool isLoading;
  SearchPage({super.key, required this.onPlay, required this.isLoading});
  final TextEditingController _searchController = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Pencarian Global", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white12)),
              child: TextField(
                controller: _searchController, style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Masukkan artis atau judul lagu...', hintStyle: TextStyle(color: Colors.white.withOpacity(0.4)),
                  border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  suffixIcon: IconButton(icon: const Icon(Icons.search_rounded, color: archiveAccentColor), onPressed: () { FocusScope.of(context).unfocus(); onPlay(_searchController.text); }),
                ),
                onSubmitted: (value) => onPlay(value),
              ),
            ),
            const SizedBox(height: 30),
            if (isLoading) const Center(child: CircularProgressIndicator(color: archiveAccentColor)),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// HALAMAN 3: KOLEKSI KAMU
// ==========================================
class LibraryPage extends StatefulWidget {
  final Function(String) onPlay;
  final List<String> favoriteSongs;
  final Function(String) onRemoveFavorite;

  const LibraryPage({super.key, required this.onPlay, required this.favoriteSongs, required this.onRemoveFavorite});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  Map<String, List<String>> _customPlaylists = {};
  final TextEditingController _playlistController = TextEditingController();
  
  String _activeChip = "Playlist";

  @override
  void initState() {
    super.initState();
    _loadPlaylists();
  }

  Future<void> _loadPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    String? data = prefs.getString('custom_playlists');
    if (data != null) {
      Map<String, dynamic> decoded = jsonDecode(data);
      setState(() { _customPlaylists = decoded.map((key, value) => MapEntry(key, List<String>.from(value))); });
    }
  }

  Future<void> _createPlaylist(String name) async {
    if (name.isEmpty || _customPlaylists.containsKey(name)) return;
    final prefs = await SharedPreferences.getInstance();
    setState(() { _customPlaylists[name] = []; });
    await prefs.setString('custom_playlists', jsonEncode(_customPlaylists));
  }

  void _showCreateDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text("Nama Playlist", style: TextStyle(color: Colors.white)),
        content: TextField(controller: _playlistController, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(hintText: "Nama...", hintStyle: TextStyle(color: Colors.white30))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Batal", style: TextStyle(color: Colors.white70))),
          TextButton(onPressed: () { _createPlaylist(_playlistController.text); _playlistController.clear(); Navigator.pop(context); }, child: const Text("Buat", style: TextStyle(color: archiveAccentColor))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 16.0, bottom: 8.0),
            child: Row(
              children: [
                const CircleAvatar(radius: 18, backgroundColor: archiveAccentColor, child: Text("AM", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 14))),
                const SizedBox(width: 12),
                const Text("Koleksi Kamu", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                const Spacer(),
                const Icon(Icons.search_rounded, color: Colors.white, size: 28),
                const SizedBox(width: 16),
                IconButton(icon: const Icon(Icons.add, color: Colors.white, size: 28), onPressed: _showCreateDialog, padding: EdgeInsets.zero, constraints: const BoxConstraints()),
              ],
            ),
          ),
          
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Row(
              children: [
                _buildFilterChip("Playlist"),
                const SizedBox(width: 10),
                _buildFilterChip("Album"),
                const SizedBox(width: 10),
                _buildFilterChip("Artis"),
              ],
            ),
          ),
          
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Fitur mengurutkan segera hadir!"), duration: Duration(seconds: 1))),
                  child: const Row(
                    children: [
                      Icon(Icons.swap_vert_rounded, color: Colors.white70, size: 20),
                      SizedBox(width: 8),
                      Text("Terakhir", style: TextStyle(color: Colors.white70, fontSize: 14)),
                    ],
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Tampilan Grid segera hadir!"), duration: Duration(seconds: 1))),
                  child: const Icon(Icons.grid_view_rounded, color: Colors.white70, size: 20),
                )
              ],
            ),
          ),
          
          Expanded(
            child: _activeChip == "Album"
              ? const Center(child: Text("Belum ada album yang disimpan.", style: TextStyle(color: Colors.white54, fontSize: 16)))
              : _activeChip == "Artis"
                ? const Center(child: Text("Belum ada artis yang diikuti.", style: TextStyle(color: Colors.white54, fontSize: 16)))
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 8.0),
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
                        leading: Container(
                          width: 60, height: 60,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [archiveAccentColor, Colors.blueAccent], begin: Alignment.topLeft, end: Alignment.bottomRight),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.favorite, color: Colors.white, size: 28),
                        ),
                        title: const Text("Lagu yang Disukai", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
                        subtitle: Row(
                          children: [
                            const Icon(Icons.push_pin, color: archiveAccentColor, size: 14),
                            const SizedBox(width: 4),
                            Text("Playlist • ${widget.favoriteSongs.length} lagu", style: const TextStyle(color: Colors.white70, fontSize: 13)),
                          ],
                        ),
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(
                            builder: (context) => LikedSongsScreen(favoriteSongs: widget.favoriteSongs, onPlay: widget.onPlay, onRemove: widget.onRemoveFavorite)
                          ));
                        },
                      ),
                      if (_customPlaylists.isEmpty)
                        const Padding(padding: EdgeInsets.all(20.0), child: Center(child: Text("Belum ada playlist buatanmu.", style: TextStyle(color: Colors.white30))))
                      else
                        ..._customPlaylists.entries.map((entry) {
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
                            leading: Container(width: 60, height: 60, color: Colors.grey[850], child: const Icon(Icons.music_note, color: Colors.white54, size: 30)),
                            title: Text(entry.key, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
                            subtitle: const Text("Playlist • ArchiveMusic", style: TextStyle(color: Colors.white70, fontSize: 13)),
                          );
                        }).toList(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label) {
    bool isActive = _activeChip == label;
    return GestureDetector(
      onTap: () {
        setState(() => _activeChip = label);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? archiveAccentColor : Colors.transparent,
          border: Border.all(color: isActive ? archiveAccentColor : Colors.white30),
          borderRadius: BorderRadius.circular(20)
        ),
        child: Text(label, style: TextStyle(color: isActive ? Colors.black : Colors.white, fontSize: 13, fontWeight: isActive ? FontWeight.bold : FontWeight.normal)),
      ),
    );
  }
}

// ==========================================
// HALAMAN: LAGU YANG DISUKAI
// ==========================================
class LikedSongsScreen extends StatelessWidget {
  final List<String> favoriteSongs;
  final Function(String) onPlay;
  final Function(String) onRemove;

  const LikedSongsScreen({super.key, required this.favoriteSongs, required this.onPlay, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent, elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16.0), child: Text("Lagu yang Disukai", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white))),
          Padding(
            padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 4.0, bottom: 16.0),
            child: Row(
              children: [
                Text("${favoriteSongs.length} lagu", style: const TextStyle(color: Colors.white54, fontSize: 14)),
                const Spacer(),
                const Icon(Icons.shuffle, color: archiveAccentColor, size: 28),
                const SizedBox(width: 16),
                GestureDetector(
                  onTap: () {
                    if (favoriteSongs.isNotEmpty) { onPlay(favoriteSongs.first); Navigator.pop(context); }
                  },
                  child: Container(
                    height: 50, width: 50, decoration: const BoxDecoration(shape: BoxShape.circle, color: archiveAccentColor),
                    child: const Icon(Icons.play_arrow, color: Colors.black, size: 32),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: favoriteSongs.isEmpty
                ? const Center(child: Text("Belum ada lagu favorit.", style: TextStyle(color: Colors.white54)))
                : ListView.builder(
                    itemCount: favoriteSongs.length,
                    itemBuilder: (context, index) {
                      final song = favoriteSongs[index];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.network("https://ui-avatars.com/api/?name=${Uri.encodeComponent(song)}&background=random&size=100", width: 50, height: 50),
                        ),
                        title: Text(song, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
                        subtitle: const Text("ArchiveMusic", style: TextStyle(color: Colors.white54, fontSize: 13)),
                        onTap: () { onPlay(song); Navigator.pop(context); },
                        trailing: IconButton(
                          icon: const Icon(Icons.favorite, color: archiveAccentColor),
                          onPressed: () {
                            onRemove(song);
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Dihapus dari favorit"), duration: Duration(seconds: 1)));
                            Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => this));
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// LAYAR PEMUTAR & FITUR LIRIK (INTEGRASI GENIUS API)
// ==========================================
class FullPlayerScreen extends StatefulWidget {
  final AudioPlayer audioPlayer;
  final String title;
  final String artist;
  final String albumArtUrl;
  final Color dominantColor;
  final bool isFavorite;
  final VoidCallback onFavoriteToggle;

  const FullPlayerScreen({
    super.key, required this.audioPlayer, required this.title, required this.artist, required this.albumArtUrl, required this.dominantColor, required this.isFavorite, required this.onFavoriteToggle,
  });

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  late bool _isFav;
  late Future<String> _lyricsFuture;

  @override
  void initState() {
    super.initState();
    _isFav = widget.isFavorite;
    _lyricsFuture = _fetchLyrics();
  }

  // MESIN TRIPLE-ENGINE: Prioritaskan Genius Scraping dari Backend
  Future<String> _fetchLyrics() async {
    String cleanTitle = widget.title.replaceAll(RegExp(r'\[.*?\]|\(.*?\)|Remix|Audio|Official|Lyrics|Lyric'), '').trim();
    String query = Uri.encodeComponent("$cleanTitle ${widget.artist}");
    
    // MESIN 1: Server Hugging Face Sendiri (Scraping Genius via BeautifulSoup)
    try {
      final url0 = Uri.parse('$serverUrl/lyrics?query=$query');
      final response0 = await http.get(url0, headers: {"X-API-KEY": apiKey}).timeout(const Duration(seconds: 8));
      if (response0.statusCode == 200) {
        final data0 = jsonDecode(response0.body);
        if (data0['status'] == 'success' && data0['lyrics'] != null) {
          return data0['lyrics']; // Lirik lengkap Genius dikembalikan langsung
        }
      }
    } catch (_) {} 

    // MESIN 2 (Cadangan): LRCLIB
    try {
      final url1 = Uri.parse('https://lrclib.net/api/search?q=$query');
      final response1 = await http.get(url1).timeout(const Duration(seconds: 5));
      if (response1.statusCode == 200) {
        final data1 = jsonDecode(response1.body);
        if (data1 != null && data1.isNotEmpty && data1[0]['plainLyrics'] != null) {
          return data1[0]['plainLyrics'];
        }
      }
    } catch (_) {}

    // MESIN 3 (Cadangan Terakhir): LYRICS.OVH
    try {
      final url2 = Uri.parse('https://api.lyrics.ovh/v1/${Uri.encodeComponent(widget.artist)}/${Uri.encodeComponent(cleanTitle)}');
      final response2 = await http.get(url2).timeout(const Duration(seconds: 5));
      if (response2.statusCode == 200) {
        final data2 = jsonDecode(response2.body);
        if (data2['lyrics'] != null) {
          return data2['lyrics'];
        }
      }
    } catch (_) {}

    return "Maaf, lirik tidak ditemukan di seluruh database global kami.";
  }

  void _showLyrics() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: widget.dominantColor.withOpacity(0.95),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.75,
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.white54, borderRadius: BorderRadius.circular(10)))),
              const SizedBox(height: 20),
              Text(widget.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 20),
              Expanded(
                child: FutureBuilder<String>(
                  future: _lyricsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator(color: Colors.white));
                    }
                    return SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Text(snapshot.data ?? "", style: const TextStyle(color: Colors.white, fontSize: 18, height: 1.6, fontWeight: FontWeight.w500)),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.95,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [widget.dominantColor, const Color(0xFF0A0A0A)],
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
        child: Column(
          children: [
            Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white.withOpacity(0.8), size: 32),
            const SizedBox(height: 20),
            
            Container(
              decoration: BoxDecoration(
                boxShadow: [BoxShadow(color: widget.dominantColor.withOpacity(0.4), blurRadius: 30, spreadRadius: 5, offset: const Offset(0, 10))],
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.network(widget.albumArtUrl, height: 320, width: 320, fit: BoxFit.cover)),
            ),
            const SizedBox(height: 40),
            
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                      Text(widget.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, color: Colors.white.withOpacity(0.7))),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(_isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: _isFav ? archiveAccentColor : Colors.white70, size: 28),
                  onPressed: () { setState(() => _isFav = !_isFav); widget.onFavoriteToggle(); },
                ),
              ],
            ),
            const SizedBox(height: 20),
            
            StreamBuilder<Duration>(
              stream: widget.audioPlayer.positionStream,
              builder: (context, snapshot) {
                final position = snapshot.data ?? Duration.zero;
                final duration = widget.audioPlayer.duration ?? Duration.zero;
                String formatTime(Duration d) {
                  final mins = d.inMinutes.remainder(60);
                  final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
                  return "$mins:$secs";
                }
                return Column(
                  children: [
                    SliderTheme(
                      data: SliderThemeData(trackHeight: 4, activeTrackColor: Colors.white, inactiveTrackColor: Colors.white.withOpacity(0.2), thumbColor: Colors.white),
                      child: Slider(
                        min: 0.0, max: (duration.inMilliseconds > 0) ? duration.inMilliseconds.toDouble() : 1.0, value: position.inMilliseconds.toDouble().clamp(0.0, (duration.inMilliseconds > 0) ? duration.inMilliseconds.toDouble() : 1.0),
                        onChanged: (val) => widget.audioPlayer.seek(Duration(milliseconds: val.toInt())),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(formatTime(position), style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 12)),
                        Text(formatTime(duration), style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 12)),
                      ],
                    ),
                  ],
                );
              },
            ),
            
            StreamBuilder<SequenceState?>(
              stream: widget.audioPlayer.sequenceStateStream,
              builder: (context, sequenceSnapshot) {
                final hasPrevious = widget.audioPlayer.hasPrevious;
                final hasNext = widget.audioPlayer.hasNext;

                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(Icons.shuffle_rounded, color: Colors.white.withOpacity(0.7), size: 28),
                    IconButton(icon: Icon(Icons.skip_previous_rounded, color: hasPrevious ? Colors.white : Colors.white30), iconSize: 40, onPressed: hasPrevious ? () => widget.audioPlayer.seekToPrevious() : null),
                    
                    StreamBuilder<bool>(
                      stream: widget.audioPlayer.playingStream,
                      builder: (context, snapshot) {
                        final isPlaying = snapshot.data ?? false;
                        return Container(
                          height: 70, width: 70, decoration: const BoxDecoration(shape: BoxShape.circle, color: archiveAccentColor),
                          child: IconButton(iconSize: 40, icon: Icon(isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.black), onPressed: () => isPlaying ? widget.audioPlayer.pause() : widget.audioPlayer.play()),
                        );
                      },
                    ),
                    
                    IconButton(icon: Icon(Icons.skip_next_rounded, color: hasNext ? Colors.white : Colors.white30), iconSize: 40, onPressed: hasNext ? () => widget.audioPlayer.seekToNext() : null),
                    
                    StreamBuilder<LoopMode>(
                      stream: widget.audioPlayer.loopModeStream,
                      builder: (context, snapshot) {
                        final loopMode = snapshot.data ?? LoopMode.off;
                        final isRepeating = loopMode == LoopMode.one;
                        return IconButton(
                          iconSize: 28,
                          icon: Icon(isRepeating ? Icons.repeat_one_rounded : Icons.repeat_rounded, color: isRepeating ? archiveAccentColor : Colors.white.withOpacity(0.7)),
                          onPressed: () { widget.audioPlayer.setLoopMode(isRepeating ? LoopMode.off : LoopMode.one); },
                        );
                      },
                    ),
                  ],
                );
              },
            ),
            const Spacer(),
            
            GestureDetector(
              onTap: _showLyrics,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lyrics_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text("Tampilkan Lirik", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}