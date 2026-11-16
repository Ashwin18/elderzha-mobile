import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'referral_service.dart';

/// Whether this member should see the newest features (Refer & Earn,
/// Register now). The admin decides in Admin > Early Access: a list of
/// mobile numbers, or a switch that turns it on for everyone.
class FeatureFlags {
  static final ApiClient _api = ApiClient();

  static final ValueNotifier<bool> newFeatures = ValueNotifier<bool>(false);

  /// Admin-set seeds a member earns per successful referral.
  static final ValueNotifier<int> seedsPerReferral = ValueNotifier<int>(100);

  /// Zha Seeds this member has earned so far, and seeds not yet celebrated.
  static final ValueNotifier<int> seedsTotal = ValueNotifier<int>(0);
  static int unseenSeeds = 0;

  /// True once this member has paid (Refer & Grow is unlocked for them).
  static final ValueNotifier<bool> referEligible = ValueNotifier<bool>(false);

  /// How many friends have joined through this member's referral.
  static final ValueNotifier<int> referCount = ValueNotifier<int>(0);

  static Future<void> load() async {
    final res = await _api.safeGet('/user/features');
    if (res != null && res['status'] == true && res['data'] is Map) {
      final d = res['data'] as Map;
      seedsPerReferral.value = int.tryParse('${d['seeds_per_referral'] ?? 100}') ?? 100;
      seedsTotal.value = int.tryParse('${d['seeds_total'] ?? 0}') ?? 0;
      unseenSeeds = int.tryParse('${d['unseen_seeds'] ?? 0}') ?? 0;
      newFeatures.value = d['new_features'] == true;
    }
    if (newFeatures.value) {
      final r = await ReferralService.load();
      if (r != null) {
        referEligible.value = r['eligible'] == true;
        final st = r['stats'];
        referCount.value = st is Map ? (int.tryParse('${st['total'] ?? 0}') ?? 0) : 0;
        seedsTotal.value = int.tryParse('${r['seeds_total'] ?? 0}') ?? seedsTotal.value;
      }
    }
  }

  static void reset() {
    newFeatures.value = false;
    referEligible.value = false;
    referCount.value = 0;
    seedsTotal.value = 0;
    unseenSeeds = 0;
  }
}
