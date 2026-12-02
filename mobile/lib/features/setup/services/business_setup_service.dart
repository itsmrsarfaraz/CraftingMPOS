import '../models/business_setup_request.dart';
import '../models/business_setup_result.dart';

abstract interface class BusinessSetupService {
  Future<BusinessSetupResult> setupBusiness(BusinessSetupRequest request);
}
