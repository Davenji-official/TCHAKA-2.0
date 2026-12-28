import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

Future<VideoPlayerController> createVideoControllerImpl(XFile file) async =>
    VideoPlayerController.networkUrl(Uri.parse(file.path));
