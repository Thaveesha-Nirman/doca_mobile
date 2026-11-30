import '../models/community_post.dart';

/// Defines how the app fetches posts for the community feed.
abstract class CommunityPostRepository {
  Future<List<CommunityPost>> fetchPosts();
}
