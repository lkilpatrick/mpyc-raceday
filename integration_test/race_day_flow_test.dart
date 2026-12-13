import 'package:integration_test/integration_test.dart';

import '../test/widget/cancel_and_reset_test.dart' as reset;
import '../test/widget/mobile_feature_qa_test.dart' as mobile_qa;
import '../test/widget/start_sequence_timer_test.dart' as sequence;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  reset.main();
  sequence.registerSequenceTests();
  mobile_qa.registerMobileFeatureQaTests();
}
