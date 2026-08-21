import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import 'quiz_screen.dart';
import 'learning_map_screen.dart';
import 'flashcard_screen.dart';
import 'profile_screen.dart';

import '../models/chat_message.dart';

import '../services/ai_service.dart';
import '../services/chunk_service.dart';
import '../services/data_proxy_service.dart';
import '../services/embedding_service.dart';
import '../services/rag_service.dart';
import '../services/summary_service.dart';
import '../services/quiz_service.dart';
import '../services/file_extractor_service.dart';
import '../services/flashcard_service.dart';
import '../services/local_storage_service.dart';

import '../themes/app_page_route.dart';
import '../themes/app_theme.dart';
import '../themes/theme_aware_state.dart';
import '../themes/theme_controller.dart';
import '../widgets/app_background.dart';
import '../widgets/app_button.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/loading_dialog.dart';
import '../widgets/top_nav.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with ThemeAwareState<HomeScreen> {
  final AIService aiService = AIService();
  final RagService ragService = RagService();
  final SummaryService summaryService = SummaryService();
  final QuizService quizService = QuizService();
  final FlashcardService flashcardService = FlashcardService();
  final LocalStorageService localStorage =LocalStorageService();

  final TextEditingController questionController =TextEditingController();

  final TextEditingController searchController =TextEditingController();

  final ScrollController scrollController =ScrollController();

  final ScrollController chatScrollController =ScrollController();

  // Anchors the real chat/question box further down the page so the
  // hero's "Ask MindMesh" button can scroll to it instead of trying
  // to submit anything itself (askAI() reads from questionController,
  // which lives down here, not in the hero).
  final GlobalKey _chatSectionKey = GlobalKey();

  void _scrollToChatSection() {
    final ctx = _chatSectionKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      alignment: 0.05,
    );
  }

  void scrollChatToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (chatScrollController.hasClients) {
        chatScrollController.animateTo(
          chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  List<Map<String, dynamic>> uploadedFiles = [];
  List<ChatMessage> messages = [];

  bool isUploading = false;
  bool isThinking = false;

  @override
  void initState() {
    super.initState();
    loadUploadedFiles();
  }

  Future<void> loadUploadedFiles() async {
  final user = FirebaseAuth.instance.currentUser;

  if (user == null) return;

  // --------------------------------------------------
  // 1. LOAD LOCAL CACHE FIRST
  // --------------------------------------------------

  try {
    final localFiles =
        await localStorage.loadDocuments();

    if (localFiles.isNotEmpty && mounted) {
      setState(() {
        uploadedFiles = localFiles;
      });
    }
  } catch (e) {
    print('Could not load local documents: $e');
  }

  // --------------------------------------------------
  // 2. TRY SUPABASE
  // --------------------------------------------------

  try {
    final data = await DataProxyService.listDocuments();

    var cloudFiles =
        List<Map<String, dynamic>>.from(data);

    print(
      'Loaded ${cloudFiles.length} documents from Supabase.',
    );

    // --------------------------------------------------
    // 3. WE'RE ONLINE — RETRY ANY DOCUMENTS THAT ONLY
    // EXIST LOCALLY (e.g. uploaded while offline, or an
    // earlier sync attempt that failed partway).
    // --------------------------------------------------

    cloudFiles = await _syncPendingLocalDocuments(user, cloudFiles);

    // Save the merged copy locally (synced files are now
    // authoritative cloud rows; anything still pending is
    // kept so it isn't lost).
    await localStorage.saveDocuments(
      cloudFiles,
    );

    if (mounted) {
      setState(() {
        uploadedFiles = cloudFiles;
      });
    }
  } catch (e) {
    // Internet unavailable or Supabase unavailable.
    // Keep whatever was loaded from local storage.
    print(
      'Supabase unavailable. Using local documents: $e',
    );
  }
}

  // Looks for documents that were saved locally but never made it
  // to Supabase (is_local == true, and no cloud row shares its
  // file_id), and tries to push their cached text chunks up now
  // that we know we have connectivity. This is what lets a document
  // uploaded fully offline still become searchable/summarizable
  // across devices once the connection comes back, without the
  // user having to do anything.
  //
  // Note: only the extracted TEXT is cached locally, not the
  // original file bytes, so this can restore chat/summary/quiz/
  // flashcards for a pending document, but not the "Open File"
  // link unless the original Storage upload had already succeeded
  // before the sync failed (tracked via storage_synced).
  Future<List<Map<String, dynamic>>> _syncPendingLocalDocuments(
    User user,
    List<Map<String, dynamic>> cloudFiles,
  ) async {
    final localFiles = await localStorage.loadDocuments();

    final cloudFileIds =
        cloudFiles.map((f) => f['file_id']?.toString()).toSet();

    final pendingByFileId = <String, List<Map<String, dynamic>>>{};

    for (final file in localFiles) {
      final isLocal = file['is_local'] == true;
      final fileId = file['file_id']?.toString();

      if (isLocal && fileId != null && !cloudFileIds.contains(fileId)) {
        pendingByFileId.putIfAbsent(fileId, () => []).add(file);
      }
    }

    if (pendingByFileId.isEmpty) {
      return cloudFiles;
    }

    final stillPending = <Map<String, dynamic>>[];
    var anySynced = false;

    for (final entry in pendingByFileId.entries) {
      final localRowsForFile = entry.value;

      final rows = localRowsForFile.map((row) {
        final storageSynced = row['storage_synced'] == true;
        return {
          'owner_email': row['owner_email'],
          'file_name': row['file_name'],
          'file_id': row['file_id'],
          'storage_path': storageSynced ? row['storage_path'] : null,
          'chunk_number': row['chunk_number'],
          'content': row['content'],
        };
      }).toList();

      try {
        final rowsWithEmbeddings = await _attachEmbeddings(rows);
        await DataProxyService.insertDocuments(rowsWithEmbeddings);
        anySynced = true;
        print('Synced pending document "${entry.key}" to the cloud.');
      } catch (e) {
        print('Could not sync pending document "${entry.key}" yet: $e');
        stillPending.addAll(localRowsForFile);
      }
    }

    var finalCloudFiles = cloudFiles;

    if (anySynced) {
      final refreshed = await DataProxyService.listDocuments();

      finalCloudFiles = List<Map<String, dynamic>>.from(refreshed);
    }

    return [...finalCloudFiles, ...stillPending];
  }

  void scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 300), () {
      if (!scrollController.hasClients) return;

      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> askAI() async {
    final question =
        questionController.text.trim();

    if (question.isEmpty) return;

    questionController.clear();

    setState(() {
      messages.add(
        ChatMessage(
          text: question,
          isUser: true,
        ),
      );

      isThinking = true;
    });

    scrollToBottom();

    try {
      final context =
          await ragService.getContext(question);

      final answer = await aiService.askAI(
        question,
        context,
      );

      setState(() {
        messages.add(
          ChatMessage(
            text: answer,
            isUser: false,
          ),
        );

        isThinking = false;
      });

      scrollChatToBottom();
      
    } catch (e) {
      setState(() {
        messages.add(
          ChatMessage(
            text: "Error: $e",
            isUser: false,
          ),
        );

        isThinking = false;
      });

      scrollChatToBottom();
    }

    scrollToBottom();
  }

// Computes an embedding for each row's content and attaches it as
// an 'embedding' field, so semantic search can find this document
// later. This is entirely best-effort: if no OpenAI key has been
// configured yet (see README), or the request fails for any other
// reason, the rows are returned unchanged and simply upload without
// embeddings — keyword search still works either way, and a
// document can always be backfilled with embeddings later from
// Profile & Settings.
Future<List<Map<String, dynamic>>> _attachEmbeddings(
  List<Map<String, dynamic>> rows,
) async {
  try {
    final texts = rows.map((r) => r['content'].toString()).toList();

    // The embedding proxy caps a single request at 50 inputs, so
    // large documents are embedded in batches.
    const batchSize = 50;
    final embeddings = <List<double>>[];

    for (var i = 0; i < texts.length; i += batchSize) {
      final batch = texts.sublist(
        i,
        i + batchSize > texts.length ? texts.length : i + batchSize,
      );
      embeddings.addAll(await EmbeddingService.embed(batch));
    }

    if (embeddings.length != rows.length) {
      print(
        'Embedding count mismatch (${embeddings.length} for '
        '${rows.length} chunks) — uploading without embeddings.',
      );
      return rows;
    }

    return [
      for (var i = 0; i < rows.length; i++)
        {...rows[i], 'embedding': embeddings[i]},
    ];
  } catch (e) {
    print('Could not compute embeddings (semantic search skipped): $e');
    return rows;
  }
}

Future<void> pickPDF() async {
  try {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'txt'],
      withData: true,
    );

    if (result == null || result.files.isEmpty) {
      return;
    }

    final file = result.files.single;

    if (file.bytes == null) {
      throw Exception('Could not read the selected file.');
    }

    final user = FirebaseAuth.instance.currentUser;

    if (user == null || user.email == null) {
      throw Exception('Please log in before uploading a document.');
    }

    setState(() {
      isUploading = true;
    });

    // --------------------------------------------------
    // 1. READ THE FILE
    // --------------------------------------------------

    final fileBytes = file.bytes!;

    final extension =
        (file.extension ?? '').toLowerCase().trim();

    final extractedText = await FileExtractorService.extractText(
      fileBytes,
      extension,
    );

    if (extractedText.trim().isEmpty) {
      throw Exception(
        'Could not extract any text from this file.',
      );
    }

    // --------------------------------------------------
    // 2. SPLIT INTO CHUNKS
    // --------------------------------------------------

    final chunks =
        ChunkService.splitText(extractedText);

    if (chunks.isEmpty) {
      throw Exception(
        'No usable text chunks were created.',
      );
    }

    final fileName = file.name;

    // Store each user's file inside their own folder.
    // This is the file that the Open button will open,
    // once/if the Storage upload below succeeds.
    final storagePath = '${user.uid}/$fileName';

    final contentType =
        extension == 'txt' ? 'text/plain' : 'application/pdf';

    final rows = <Map<String, dynamic>>[];

    for (int i = 0; i < chunks.length; i++) {
      rows.add({
        'owner_email': user.email,
        'file_name': fileName,
        'file_id': fileName,
        'storage_path': storagePath,
        'chunk_number': i,
        'content': chunks[i],
      });
    }

    // --------------------------------------------------
    // 3. SAVE LOCALLY FIRST — this happens unconditionally,
    // even with zero connectivity, so the document is never
    // lost just because the network calls below fail.
    // --------------------------------------------------

    final existingLocalFiles =
        await localStorage.loadDocuments();

    // Remove an old cached copy of the same file.
    final cleanedLocalFiles =
        existingLocalFiles.where((existing) {
      return existing['file_id'] != fileName;
    }).toList();

    final localRows = rows.map((row) {
      return {
        ...row,
        // Negative IDs distinguish local rows from
        // Supabase rows.
        'id': -(row['chunk_number'] as int) - 1,
        'is_local': true,
        'storage_synced': false,
      };
    }).toList();

    var updatedLocalFiles = [
      ...cleanedLocalFiles,
      ...localRows,
    ];

    await localStorage.saveDocuments(
      updatedLocalFiles,
    );

    // Show the document immediately.
    if (mounted) {
      setState(() {
        uploadedFiles = updatedLocalFiles;
      });
    }

    // --------------------------------------------------
    // 4. TRY TO SYNC TO THE CLOUD
    // --------------------------------------------------

    bool storageSynced = false;

    try {
      // Server always uploads to upsert: true so retrying the same
      // file name (e.g. after a previous partial failure) overwrites
      // cleanly instead of failing with "resource already exists".
      await DataProxyService.uploadDocumentFile(
        fileName: fileName,
        contentType: contentType,
        bytes: fileBytes,
      );

      storageSynced = true;
    } catch (e) {
      print('Storage upload failed (will retry later): $e');
    }

    if (storageSynced) {
      try {
        // Remove an existing cloud copy first so retrying
        // the same file does not create duplicate chunks.
        await DataProxyService.deleteDocumentsByFileId(fileName);

        // Best-effort: adds an 'embedding' field to each row so
        // semantic search can find this document later. Silently
        // skipped if OpenAI hasn't been set up yet.
        final rowsWithEmbeddings = await _attachEmbeddings(rows);

        // ONE batch insert instead of one request per chunk.
        await DataProxyService.insertDocuments(rowsWithEmbeddings);

        print(
          'Uploaded ${rows.length} chunks in one batch.',
        );

        // Refresh from Supabase so the local IDs are replaced
        // by the real Supabase IDs.
        await loadUploadedFiles();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '"$fileName" uploaded successfully.',
              ),
            ),
          );
        }

        // Fully synced — nothing left to do.
        return;
      } catch (e) {
        print('Document row sync failed (will retry later): $e');
      }
    }

    // --------------------------------------------------
    // 5. NOT FULLY SYNCED — remember what we DO know
    // (whether the file itself reached Storage) so a later
    // automatic retry (see _syncPendingLocalDocuments) can
    // pick up where this left off instead of guessing.
    // --------------------------------------------------

    final refreshedLocalRows = localRows.map((row) {
      return {...row, 'storage_synced': storageSynced};
    }).toList();

    updatedLocalFiles = [
      ...cleanedLocalFiles,
      ...refreshedLocalRows,
    ];

    await localStorage.saveDocuments(updatedLocalFiles);

    if (mounted) {
      setState(() {
        uploadedFiles = updatedLocalFiles;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Saved on this device. It'll finish syncing to the "
            "cloud automatically next time you're online.",
          ),
        ),
      );
    }
  } catch (e) {
    print('PDF UPLOAD ERROR: $e');

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not process file: $e',
          ),
        ),
      );
    }
  } finally {
    if (mounted) {
      setState(() {
        isUploading = false;
      });
    }
  }
}
Future<void> openPDF(Map<String, dynamic> file) async {
  // IMPORTANT: file_id is only the database identifier.
  // The actual PDF lives in Supabase Storage at storage_path.
  final storagePath = file['storage_path']?.toString();

  if (storagePath == null || storagePath.isEmpty) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('PDF storage information is missing.'),
      ),
    );
    return;
  }

  try {
    print('Opening PDF: $storagePath');

    final signedUrl = await DataProxyService.getSignedUrl(storagePath);

    print('Signed URL created successfully.');

    final uri = Uri.parse(signedUrl);

    final success = await launchUrl(
      uri,
      mode: LaunchMode.platformDefault,
      webOnlyWindowName: '_blank',
    );

    print('Launch result: $success');

    if (!success) {
      throw Exception(
        'Browser could not open the PDF URL.',
      );
    }
  } catch (e) {
    print('OPEN PDF ERROR: $e');

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Could not open file: $e',
        ),
        duration: const Duration(seconds: 5),
      ),
    );
  }
}
  Future<void> summarizePDF(
      String content) async {
    setState(() {
      isThinking = true;
    });

    showLoadingDialog(context, 'Summarizing your document...');

    try {
      final summary =
          await summaryService.summarize(content);

      setState(() {
        messages.add(
          ChatMessage(
            text: summary,
            isUser: false,
          ),
        );
      });

      scrollToBottom();
    } catch (e) {
      setState(() {
        messages.add(
          ChatMessage(
            text: "Summary failed:\n$e",
            isUser: false,
          ),
        );
      });
    }

    if (mounted) hideLoadingDialog(context);

    setState(() {
      isThinking = false;
    });
  }

  Future<void> openFlashcards(Map<String, dynamic> file) async {
    if (!mounted) return;

    setState(() => isThinking = true);

    showLoadingDialog(context, 'Generating flashcards...');

    try {
      final cards = await flashcardService.generateFlashcards(
        file['content'].toString(),
      );

      if (!mounted) return;

      hideLoadingDialog(context);
      setState(() => isThinking = false);

      await Navigator.push(
        context,
        AppPageRoute(
          page: FlashcardScreen(
            cards: cards,
            documentName: file['file_name']?.toString(),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      hideLoadingDialog(context);
      setState(() => isThinking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not generate flashcards: $e')),
      );
    }
  }

  Future<void> openAdaptiveQuiz(Map<String, dynamic> file) async {
    if (!mounted) return;

    setState(() => isThinking = true);

    showLoadingDialog(context, 'Building your adaptive quiz...');

    try {
      final questions = await quizService.generateQuiz(
        file['content'].toString(),
        documentName: file['file_name']?.toString(),
      );

      if (!mounted) return;

      hideLoadingDialog(context);
      setState(() => isThinking = false);

      await Navigator.push(
        context,
        AppPageRoute(
          page: QuizScreen(
            questions: questions,
            documentName: file['file_name']?.toString(),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      hideLoadingDialog(context);
      setState(() => isThinking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not generate adaptive quiz: $e')),
      );
    }
  }

Future<void> deleteFile(int id) async {
  try {
    // Delete locally first.
    final localFiles =
        await localStorage.loadDocuments();

    final updatedLocalFiles = localFiles
        .where(
          (file) => file["id"] != id,
        )
        .toList();

    await localStorage.saveDocuments(
      updatedLocalFiles,
    );

    if (mounted) {
      setState(() {
        uploadedFiles = updatedLocalFiles;
      });
    }

    // Local-only IDs are negative.
    // They don't exist in Supabase.
    if (id > 0) {
      try {
        // Scoped to the caller's own verified email server-side —
        // no client can delete another user's document by id anymore.
        await DataProxyService.deleteDocumentById(id);
      } catch (e) {
        print(
          'Could not delete cloud document: $e',
        );
      }
    }

    await loadUploadedFiles();
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Delete failed: $e',
          ),
        ),
      );
    }
  }
}

  @override
  void dispose() {
    questionController.dispose();
    searchController.dispose();
    scrollController.dispose();
    chatScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final groupedFiles = <String, Map<String, dynamic>>{};

for (final file in uploadedFiles) {
  final fileName = file["file_name"]?.toString() ?? "Unknown";

  if (!groupedFiles.containsKey(fileName)) {
    groupedFiles[fileName] = {
      ...file,
      "content": file["content"]?.toString() ?? "",
    };
  } else {
    final existing = groupedFiles[fileName]!;

    final oldContent =
        existing["content"]?.toString() ?? "";

    final newContent =
        file["content"]?.toString() ?? "";

    if (newContent.isNotEmpty) {
      existing["content"] = oldContent.isEmpty
          ? newContent
          : "$oldContent\n\n$newContent";
    }
  }
}

final allDisplayFiles = groupedFiles.values.toList();

final filteredFiles = allDisplayFiles.where((file) {
  final search =
      searchController.text.toLowerCase();

  return file["file_name"]
      .toString()
      .toLowerCase()
      .contains(search);
}).toList();

    final user =
        FirebaseAuth.instance.currentUser;

    final headerColors = AppColors.of(ThemeController.instance.isDark);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: headerColors.cardBackground.withOpacity(0.92),
        elevation: 0,
        centerTitle: false,
        titleSpacing: 18,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: headerColors.border),
        ),
        title: Text(
          "MindMesh",
          style: GoogleFonts.playfairDisplay(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: headerColors.textPrimary,
          ),
        ),
        actions: [
          SizedBox(
            // Fixed width so the horizontal scroller below has a
            // finite extent to lay out against (a bare
            // SingleChildScrollView as a direct, non-flex Row child
            // gets unbounded width from AppBar's actions row, which
            // crashes at runtime without this).
            width: 230,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TopNav(
                  active: TopNavItem.home,
                  onHomeTap: () {},
                  onKnowledgeMapTap: () {
                    Navigator.push(
                      context,
                      AppPageRoute(
                        page: const LearningMapScreen(),
                      ),
                    );
                  },
                  onProfileTap: () {
                    Navigator.push(
                      context,
                      AppPageRoute(
                        page: ProfileScreen(
                          documentCount: allDisplayFiles.length,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),

      body: LayoutBuilder(
        builder: (context, constraints) {
          final width =
              constraints.maxWidth;

          final isPhone =
              width < 600;

          final isTablet =
              width >= 600 &&
                  width < 1000;

          final horizontalPadding =
              isPhone
                  ? 14.0
                  : (isTablet ? 28.0 : 40.0);

          final maxContentWidth =
              isPhone
                  ? double.infinity
                  : 1000.0;

          final colors = AppColors.of(ThemeController.instance.isDark);

          return Stack(
            children: [
              const AppBackground(),

              SingleChildScrollView(
                controller:
                    scrollController,

                padding:
                    EdgeInsets.symmetric(
                  horizontal:
                      horizontalPadding,
                  vertical:
                      isPhone ? 16 : 24,
                ),

                child: Center(
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(
                      maxWidth:
                          maxContentWidth,
                    ),

                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.stretch,

                      children: [
                        SizedBox(
                          height:
                              isPhone ? 8 : 20,
                        ),

                        // Eyebrow tag — small pill echoing the
                        // marketing mockup's "WELCOME BACK" label.
                        Align(
                          alignment: Alignment.center,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: colors.accentPrimary.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: colors.accentSoft.withOpacity(0.5),
                              ),
                            ),
                            child: Text(
                              "WELCOME BACK",
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2.2,
                                color: colors.accentSoft,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        // Big, two-tone Playfair headline — matches
                        // the mockup's "Study like it's / a whole
                        // vibe." treatment (cream first line, rose
                        // second line) rather than one flat-colored
                        // sentence.
                        RichText(
                          textAlign: TextAlign.center,
                          text: TextSpan(
                            style: GoogleFonts.playfairDisplay(
                              fontSize:
                                  isPhone ? 40 : (isTablet ? 54 : 68),
                              fontWeight: FontWeight.w800,
                              height: 1.05,
                              letterSpacing: 0.2,
                            ),
                            children: [
                              TextSpan(
                                text: "Study like it's\n",
                                style: TextStyle(color: colors.textPrimary),
                              ),
                              TextSpan(
                                text: "a whole vibe.",
                                style: TextStyle(color: colors.accentSoft),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 10),

                        Text(
                          user?.email ?? "",
                          textAlign:
                              TextAlign.center,

                          overflow:
                              TextOverflow.ellipsis,

                          style: TextStyle(
                            fontSize:
                                isPhone
                                    ? 13.5
                                    : 15,

                            color:
                                colors.textSecondary,
                          ),
                        ),

                        SizedBox(
                          height:
                              isPhone
                                  ? 26
                                  : 34,
                        ),

                        // CTA row — side-by-side on wider screens,
                        // stacked on phones. "Ask MindMesh" scrolls
                        // down to the real chat box (which owns the
                        // actual question input) instead of trying to
                        // submit anything from up here.
                        isPhone
                            ? Column(
                                children: [
                                  AppButton(
                                    label: "Ask MindMesh",
                                    icon: Icons.auto_awesome,
                                    width: double.infinity,
                                    onPressed: _scrollToChatSection,
                                  ),
                                  const SizedBox(height: 12),
                                  AppButton(
                                    label: "Upload Study Material",
                                    icon: Icons.upload_file,
                                    variant: AppButtonVariant.outline,
                                    isLoading: isUploading,
                                    width: double.infinity,
                                    onPressed:
                                        isUploading ? null : pickPDF,
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    child: AppButton(
                                      label: "Ask MindMesh",
                                      icon: Icons.auto_awesome,
                                      width: double.infinity,
                                      onPressed: _scrollToChatSection,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: AppButton(
                                      label: "Upload Study Material",
                                      icon: Icons.upload_file,
                                      variant: AppButtonVariant.outline,
                                      isLoading: isUploading,
                                      width: double.infinity,
                                      onPressed:
                                          isUploading ? null : pickPDF,
                                    ),
                                  ),
                                ],
                              ),

                        const SizedBox(height: 14),

                        TextField(
                          controller:
                              searchController,

                          decoration:
                              InputDecoration(
                            hintText:
                                "Search your study materials...",

                            hintStyle:
                                TextStyle(
                              color:
                                  colors.textMuted,
                            ),

                            prefixIcon:
                                Icon(
                              Icons.search,
                              color:
                                  colors.textSecondary,
                            ),

                            filled: true,

                            fillColor:
                                colors.cardBackground.withOpacity(0.92),

                            border:
                                OutlineInputBorder(
                              borderRadius:
                                  BorderRadius
                                      .circular(
                                14,
                              ),

                              borderSide:
                                  BorderSide(
                                color:
                                    colors.border,
                              ),
                            ),

                            enabledBorder:
                                OutlineInputBorder(
                              borderRadius:
                                  BorderRadius
                                      .circular(
                                14,
                              ),

                              borderSide:
                                  BorderSide(
                                color:
                                    colors.border,
                              ),
                            ),

                            focusedBorder:
                                OutlineInputBorder(
                              borderRadius:
                                  BorderRadius
                                      .circular(
                                14,
                              ),

                              borderSide:
                                  BorderSide(
                                color:
                                    colors.accentSoft,
                                width: 2,
                              ),
                            ),
                          ),

                          onChanged: (_) {
                            setState(() {});
                          },
                        ),

                        const SizedBox(
                          height: 22,
                        ),

                        if (filteredFiles
                            .isNotEmpty)
                          Card(
                            color:
                                colors.cardBackground.withOpacity(0.94),

                            elevation: 8,

                            child: Padding(
                              padding:
                                  EdgeInsets.all(
                                isPhone
                                    ? 12
                                    : 16,
                              ),

                              child: Column(
                                children: [
                                  Icon(
                                    Icons
                                        .menu_book_rounded,

                                    color:
                                        colors.textSecondary,

                                    size:
                                        isPhone
                                            ? 46
                                            : 55,
                                  ),

                                  const SizedBox(
                                    height: 8,
                                  ),

                                  Text(
                                    "Uploaded Documents",

                                    textAlign:
                                        TextAlign
                                            .center,

                                    style:
                                        TextStyle(
                                      fontSize:
                                          isPhone
                                              ? 20
                                              : 24,

                                      fontWeight:
                                          FontWeight
                                              .bold,

                                      color:
                                          colors.textSecondary,

                                      letterSpacing:
                                          0.5,
                                    ),
                                  ),

                                  const SizedBox(
                                    height: 14,
                                  ),

                                  ListView.builder(
                                    shrinkWrap:
                                        true,

                                    physics:
                                        const NeverScrollableScrollPhysics(),

                                    itemCount:
                                        filteredFiles
                                            .length,

                                    itemBuilder:
                                        (context,
                                            index) {
                                      final file =
                                          filteredFiles[
                                              index];

                                      if (isPhone) {
                                        return Container(
                                          margin:
                                              const EdgeInsets
                                                  .only(
                                            bottom: 8,
                                          ),

                                          padding:
                                              const EdgeInsets
                                                  .symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),

                                          decoration:
                                              BoxDecoration(
                                            color:
                                                colors.chipBackground.withOpacity(
                                                0.75),

                                            borderRadius:
                                                BorderRadius
                                                    .circular(
                                              10,
                                            ),

                                            border:
                                                Border.all(
                                              color:
                                                  colors.border,
                                            ),
                                          ),

                                          child:
                                              Column(
                                            children: [
                                              Row(
                                                children: [
                                                  Icon(
                                                    Icons
                                                        .picture_as_pdf,
                                                    color:
                                                        colors.accentSoft,
                                                  ),

                                                  const SizedBox(
                                                    width: 10,
                                                  ),

                                                  Expanded(
                                                    child:
                                                        Text(
                                                      file[
                                                          "file_name"],

                                                      maxLines:
                                                          2,

                                                      overflow:
                                                          TextOverflow
                                                              .ellipsis,

                                                      style:
                                                          TextStyle(
                                                        color:
                                                            colors.textPrimary,
                                                        fontSize:
                                                            15,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),

                                              const SizedBox(
                                                height: 4,
                                              ),

                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .end,

                                                children: [
                                                  // OPEN PDF
IconButton(
  icon: Icon(
    Icons.picture_as_pdf,
    color: colors.accentSoft,
  ),
  tooltip: "Open File",
  onPressed: () => openPDF(file),
),
                                                  // SUMMARIZE
                                                  IconButton(
                                                    icon:
                                                        Icon(
                                                      Icons
                                                          .summarize,

                                                      color:
                                                          colors.textSecondary,
                                                    ),

                                                    tooltip:
                                                        "Summarize",

                                                    onPressed: isThinking
                                                        ? null
                                                        : () {
                                                      summarizePDF(
                                                        file[
                                                            "content"],
                                                      );
                                                    },
                                                  ),

                                                  // FLASHCARDS
                                                  IconButton(
                                                    icon: Icon(
                                                      Icons.style,
                                                      color: colors.textSecondary,
                                                    ),
                                                    tooltip: "Flashcards",
                                                    onPressed: isThinking ? null : () => openFlashcards(file),
                                                  ),

                                                  // QUIZ
                                                  IconButton(
                                                    icon:
                                                        Icon(
                                                      Icons
                                                          .quiz,

                                                      color:
                                                          colors.accentSoft,
                                                    ),

                                                    tooltip:
                                                        "Generate Quiz",

                                                    onPressed: isThinking
                                                        ? null
                                                        : () => openAdaptiveQuiz(file),
                                                  ),

                                                  // DELETE
                                                  IconButton(
                                                    icon:
                                                        Icon(
                                                      Icons
                                                          .delete,

                                                      color:
                                                          colors.danger,
                                                    ),

                                                    tooltip:
                                                        "Delete",

                                                    onPressed:
                                                        () {
                                                      deleteFile(
                                                        file[
                                                            "id"],
                                                      );
                                                    },
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        );
                                      }

                                      return ListTile(
                                        tileColor:
                                            colors.chipBackground.withOpacity(
                                            0.75),

                                        shape:
                                            RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius
                                                  .circular(
                                            10,
                                          ),

                                          side:
                                              BorderSide(
                                            color:
                                                colors.border,
                                          ),
                                        ),

                                        contentPadding:
                                            const EdgeInsets
                                                .symmetric(
                                          horizontal: 14,
                                          vertical: 4,
                                        ),

                                        leading:
                                            Icon(
                                          Icons
                                              .picture_as_pdf,

                                          color:
                                              colors.accentSoft,
                                        ),

                                        title:
                                            Text(
                                          file[
                                              "file_name"],

                                          maxLines:
                                              2,

                                          overflow:
                                              TextOverflow
                                                  .ellipsis,

                                          style:
                                              TextStyle(
                                            color:
                                                colors.textPrimary,

                                            fontSize:
                                                16,
                                          ),
                                        ),

                                        trailing:
                                            Row(
                                          mainAxisSize:
                                              MainAxisSize
                                                  .min,

                                          children: [
                                            // OPEN PDF
                                            IconButton(
                                              icon: Icon(
                                                Icons.picture_as_pdf,
                                                color: colors.accentSoft,
                                              ),
                                              tooltip: "Open File",
                                              onPressed: () => openPDF(file),
                                            ),

                                            // SUMMARIZE
                                            IconButton(
                                              icon:
                                                  Icon(
                                                Icons
                                                    .summarize,

                                                color:
                                                    colors.textSecondary,
                                              ),

                                              tooltip:
                                                  "Summarize",

                                              onPressed: isThinking
                                                  ? null
                                                  : () {
                                                summarizePDF(
                                                  file[
                                                      "content"],
                                                );
                                              },
                                            ),

                                            // FLASHCARDS
                                            IconButton(
                                              icon: Icon(
                                                Icons.style,
                                                color: colors.textSecondary,
                                              ),
                                              tooltip: "Flashcards",
                                              onPressed: isThinking ? null : () => openFlashcards(file),
                                            ),

                                            // QUIZ
                                            IconButton(
                                              icon:
                                                  Icon(
                                                Icons
                                                    .quiz,

                                                color:
                                                    colors.accentSoft,
                                              ),

                                              tooltip:
                                                  "Generate Quiz",

                                              onPressed: isThinking
                                                  ? null
                                                  : () => openAdaptiveQuiz(file),
                                              ),

                                              // DELETE
                                            IconButton(
                                              icon:
                                                  Icon(
                                                Icons
                                                    .delete,

                                                color:
                                                    colors.danger,
                                              ),

                                              tooltip:
                                                  "Delete",

                                              onPressed:
                                                  () {
                                                deleteFile(
                                                  file[
                                                      "id"],
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),

                        SizedBox(
                          key: _chatSectionKey,
                          height: 25,
                        ),

                        TextField(
                          controller:
                              questionController,

                          maxLines:
                              isPhone ? 3 : 2,

                          decoration:
                              InputDecoration(
                            hintText:
                                "Ask your study materials...",

                            hintStyle:
                                TextStyle(
                              color:
                                  colors.textMuted,
                            ),

                            prefixIcon:
                                Icon(
                              Icons.smart_toy,

                              color:
                                  colors.textSecondary,
                            ),

                            filled: true,

                            fillColor:
                                colors.cardBackground.withOpacity(0.92),

                            border:
                                OutlineInputBorder(
                              borderRadius:
                                  BorderRadius
                                      .circular(
                                14,
                              ),

                              borderSide:
                                  BorderSide(
                                color:
                                    colors.border,
                              ),
                            ),

                            enabledBorder:
                                OutlineInputBorder(
                              borderRadius:
                                  BorderRadius
                                      .circular(
                                14,
                              ),

                              borderSide:
                                  BorderSide(
                                color:
                                    colors.border,
                              ),
                            ),

                            focusedBorder:
                                OutlineInputBorder(
                              borderRadius:
                                  BorderRadius
                                      .circular(
                                14,
                              ),

                              borderSide:
                                  BorderSide(
                                color:
                                    colors.accentSoft,

                                width: 2,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(
                          height: 12,
                        ),

                        AppButton(
                          label: "Ask MindMesh",
                          icon: Icons.auto_awesome,
                          isLoading: isThinking,
                          width: double.infinity,
                          onPressed:
                              isThinking ? null : askAI,
                        ),

                        const SizedBox(
                          height: 25,
                        ),

                        if (messages.isNotEmpty)
                          Container(
                            constraints:
                                BoxConstraints(
                              maxHeight:
                                  isPhone
                                      ? 300
                                      : 400,
                            ),

                            decoration:
                                BoxDecoration(
                              color:
                                  colors.cardBackground.withOpacity(0.90),

                              borderRadius:
                                  BorderRadius
                                      .circular(
                                16,
                              ),

                              border:
                                  Border.all(
                                color:
                                    colors.border,
                              ),
                            ),

                            child:
                                ListView.builder(
                              controller:
                                  chatScrollController,

                              padding:
                                  const EdgeInsets
                                      .all(12),

                              itemCount:
                                  messages.length,

                              itemBuilder:
                                  (context,
                                      index) {
                                return ChatBubble(
                                  message:
                                      messages[
                                          index],
                                );
                              },
                            ),
                          ),

                        const SizedBox(
                          height: 30,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}