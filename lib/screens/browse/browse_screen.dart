import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/spotlight_candidate.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/screen_header.dart';

/// Note on scope: the design shows a large searchable "all members" grid
/// with a member count. The integration guide only exposes other
/// members through `spotlight_candidates()` (today's curated deck),
/// `profile_details`, and `profile_media_for` (§3) — there's no
/// general-purpose directory function. So this screen shows the day's
/// spotlight deck, sized to whatever the member's tier quota is, rather
/// than a literal "214 members" browse-everyone experience. Search/filter
/// UI is kept but currently filters only within that day's deck client-side.
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  final _repository = SpotlightRepository();
  int _filter = 0;
  final _filters = const ['All', 'Verified'];
  String _query = '';

  List<SpotlightCandidate> _candidates = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final candidates = await _repository.spotlightCandidates();
      if (mounted) setState(() => _candidates = candidates);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<SpotlightCandidate> get _visible {
    return _candidates.where((c) {
      if (_filter == 1 && !c.isVerified) return false;
      if (_query.isNotEmpty) {
        final haystack = '${c.name ?? ''} ${c.location ?? ''}'.toLowerCase();
        if (!haystack.contains(_query.toLowerCase())) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final members = _visible;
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
                subtitle: _loading ? 'Loading...' : 'Shuffled fresh every visit',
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
                              onChanged: (v) => setState(() => _query = v),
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
                    onTap: _load,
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
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _filters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space2),
                  itemBuilder: (context, i) => GestureDetector(
                    onTap: () => setState(() => _filter = i),
                    child: AppPill(label: _filters[i], filled: i == _filter),
                  ),
                ),
              ),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : members.isEmpty
                        ? Center(
                            child: Text(
                              "No one in today's spotlight yet — check back tomorrow.",
                              style: AppTextStyles.secondary(),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: AppColors.lime,
                            child: GridView.builder(
                              padding: const EdgeInsets.only(bottom: AppDimens.space4),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: AppDimens.space3,
                                crossAxisSpacing: AppDimens.space3,
                                childAspectRatio: 0.78,
                              ),
                              itemCount: members.length,
                              itemBuilder: (context, i) {
                                final m = members[i];
                                return GestureDetector(
                                  onTap: () => context.push('/matches/member/${m.key}'),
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
                                            child: MemberAvatar(
                                              storagePath: m.photoUrl,
                                              bucket: AppConfig.bucketProfilePhotos,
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
                                                        if (m.profileId == null) return;
                                                        try {
                                                          await _repository.saveMatch(m.profileId!);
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
            ],
          ),
        ),
      ),
    );
  }
}
