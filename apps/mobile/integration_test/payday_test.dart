import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import '../test/payday_test.dart' as journeys;

void main(){
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  journeys.main();
}
