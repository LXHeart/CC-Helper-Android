import 'package:cc_helper_app/ai/dio_llm_client.dart' show kLlmModel;
import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/settings_store.dart';

/// 独立模拟已在设备上明确绑定的两项后台能力。
Future<BudgetModel> selectReviewModels(SettingsPrefs prefs) async {
  const pool = ModelPoolConfig(
    providers: [legacyProvider],
    assignments: {
      AiCapability.text: 'legacy::$kLlmModel',
      AiCapability.interview: 'legacy::$kLlmModel',
      AiCapability.announcement: 'legacy::$kLlmModel',
      AiCapability.tools: 'legacy::$kLlmModel',
      AiCapability.review: 'legacy::$kLlmModel',
      AiCapability.opener: 'legacy::$kLlmModel',
    },
  );
  await prefs.setString(kModelPoolPref, pool.encode());
  return budgetModel(pool)!;
}
