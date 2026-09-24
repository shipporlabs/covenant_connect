import 'package:covenant_connect/widgets/app_card.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/profile.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/screen_header.dart';

/// "Browse everyone", now backed by the **confirmed**
/// `GET /api/public/mobile/members` endpoint (v3 mobile API guide) —
/// paginated, server-filtered, with hidden/blocked members already
/// removed and staff shown with an "Admin" badge. This replaces the
/// earlier version of this screen, which had no browse-everyone
/// endpoint to call and showed the day's Spotlight match deck instead
/// (that limitation is gone; the curated deck now lives on Home/Matches
/// via `SpotlightRepository.fetchMatches()`).
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  final _repository = SpotlightRepository();
  bool _verifiedOnly = false;
  String _query = '';

  List<Profile> _members = [];
  List<String> _ignoredFilters = const [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;

  static const _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool resetPage = true}) async {
    setState(() => _loading = true);
    try {
      final result = await _repository.fetchMembers(
        page: 1,
        pageSize: _pageSize,
        search: _query.isEmpty ? null : _query,
        verified: _verifiedOnly ? true : null,
      );
      if (mounted) {
        setState(() {
          _members = result.members;
          _ignoredFilters = result.ignoredFilters;
          _total = result.total;
          _page = 1;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _members.length >= _total) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final result = await _repository.fetchMembers(
        page: nextPage,
        pageSize: _pageSize,
        search: _query.isEmpty ? null : _query,
        verified: _verifiedOnly ? true : null,
      );
      if (mounted) {
        setState(() {
          _members = [..._members, ...result.members];
          _page = nextPage;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _toggleVerified() {
    setState(() => _verifiedOnly = !_verifiedOnly);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final denominationLocked = _ignoredFilters.contains('denomination');

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              ScreenHeader(
                title: 'Browse members',
                subtitle: _loading ? 'Loading...' : '$_total member${_total == 1 ? '' : 's'}',
              ),
              const SizedBox(height: AppDimens.space4),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                      decoration: BoxDecoration(
                        color: AppColors.cardFillDark,
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.search, size: 18, color: AppColors.muted),
                          const SizedBox(width: AppDimens.space2),
                          Expanded(
                            child: TextField(
                              style: AppTextStyles.body(),
                              onChanged: (v) => _query = v,
                              onSubmitted: (_) => _load(),
                              decoration: InputDecoration(
                                hintText: 'Search name, city, church',
                                hintStyle: AppTextStyles.secondary(),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppDimens.space3),
                  InkWell(
                    onTap: () => _load(),
                    child: Container(
                      width: AppDimens.minTapTarget,
                      height: AppDimens.minTapTarget,
                      decoration: BoxDecoration(
                        color: AppColors.cardFillActive,
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        border: Border.all(color: AppColors.lime, width: AppDimens.borderWidth),
                      ),
                      child: const Icon(Icons.refresh, size: 18, color: AppColors.lime),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space3),
              Row(
                children: [
                  GestureDetector(
                    onTap: () {},
                    child: AppPill(label: 'All', filled: !_verifiedOnly),
                  ),
                  const SizedBox(width: AppDimens.space2),
                  GestureDetector(
                    onTap: _toggleVerified,
                    child: AppPill(label: 'Verified', filled: _verifiedOnly),
                  ),
                  if (denominationLocked) ...[
                    const SizedBox(width: AppDimens.space2),
                    Icon(Icons.lock_outline, size: 14, color: AppColors.muted),
                    const SizedBox(width: 4),
                    Text('Denomination filter needs a higher plan', style: AppTextStyles.secondary()),
                  ],
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : _members.isEmpty
                        ? Center(
                            child: Text(
                              'No members match yet — try a different search.',
                              style: AppTextStyles.secondary(),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => _load(),
                            color: AppColors.lime,
                            child: NotificationListener<ScrollNotification>(
                              onNotification: (notification) {
                                if (notification.metrics.pixels >= notification.metrics.maxScrollExtent - 200) {
                                  _loadMore();
                                }
                                return false;
                              },
                              child: GridView.builder(
                                padding: const EdgeInsets.only(bottom: AppDimens.space4),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisSpacing: AppDimens.space3,
                                  crossAxisSpacing: AppDimens.space3,
                                  childAspectRatio: 0.78,
                                ),
                                itemCount: _members.length,
                                itemBuilder: (context, i) {
                                  final m = _members[i];
                                  return GestureDetector(
                                    onTap: () => context.push('/matches/member/${m.id}'),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Stack(
                                                fit: StackFit.expand,
                                                children: [
                                                  MemberAvatar(
                                                    storagePath: m.photoUrl,
                                                    bucket: AppConfig.bucketProfilePhotos,
                                                  ),
                                                  if (m.isStaff)
                                                    Positioned(
                                                      top: AppDimens.space2,
                                                      left: AppDimens.space2,
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                        decoration: BoxDecoration(
                                                          color: AppColors.lime,
                                                          borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                                                        ),
                                                        child: Text('Admin', style: AppTextStyles.label(color: AppColors.ink)),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            Container(
                                              width: double.infinity,
                                              color: AppColors.ink,
                                              padding: const EdgeInsets.all(AppDimens.space3),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: Text(
                                                          '${m.name ?? 'Member'}${m.age != null ? ', ${m.age}' : ''}',
                                                          style: AppTextStyles.bodyBold(),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ),
                                                      GestureDetector(
                                                        onTap: () async {
                                                          try {
                                                            await _repository.saveMatch(m.id);
                                                            if (mounted) {
                                                              ScaffoldMessenger.of(context)
                                                                  .showSnackBar(const SnackBar(content: Text('Saved.')));
                                                            }
                                                          } catch (error) {
                                                            if (mounted) BackendError.showSnackBar(context, error);
                                                          }
                                                        },
                                                        child: const Icon(Icons.favorite_border, size: 16, color: AppColors.lime),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    [m.location, m.maritalStatus].whereType<String>().join(' · '),
                                                    style: AppTextStyles.secondary(),
                                                  ),
                                                  const SizedBox(height: AppDimens.space2),
                                                  if (m.isVerified) const AppPill(label: 'Verified', active: true),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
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
        ),
      ),
    );
  }
}
