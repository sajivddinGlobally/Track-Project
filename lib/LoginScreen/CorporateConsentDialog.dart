import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class CorporateConsentResult {
  final bool agreed;
  final bool termsAndPrivacyAccepted;
  final bool intermediarySoleLiabilityAcknowledged;
  final bool dpdpaPurposeAndErasureAccepted;
  final bool zeroFeeAndLocationBlindnessWarranted;

  const CorporateConsentResult({
    required this.agreed,
    required this.termsAndPrivacyAccepted,
    required this.intermediarySoleLiabilityAcknowledged,
    required this.dpdpaPurposeAndErasureAccepted,
    required this.zeroFeeAndLocationBlindnessWarranted,
  });
}

class CorporateConsentDialog extends StatefulWidget {
  final bool initialTermsAndPrivacyAccepted;
  final bool initialIntermediarySoleLiabilityAcknowledged;
  final bool initialDpdpaPurposeAndErasureAccepted;
  final bool initialZeroFeeAndLocationBlindnessWarranted;

  const CorporateConsentDialog({
    super.key,
    this.initialTermsAndPrivacyAccepted = false,
    this.initialIntermediarySoleLiabilityAcknowledged = false,
    this.initialDpdpaPurposeAndErasureAccepted = false,
    this.initialZeroFeeAndLocationBlindnessWarranted = false,
  });

  @override
  State<CorporateConsentDialog> createState() => _CorporateConsentDialogState();
}

class _CorporateConsentDialogState extends State<CorporateConsentDialog> {
  // All 4 statutory corporate checkboxes start unchecked unless re-opened after accepting.
  late bool _termsAndPrivacyAccepted;
  late bool _intermediarySoleLiabilityAcknowledged;
  late bool _dpdpaPurposeAndErasureAccepted;
  late bool _zeroFeeAndLocationBlindnessWarranted;

  int _selectedTabIndex =
      0; // 0 = Corporate Privacy Policy, 1 = Corporate Terms of Use
  bool _isPolicyExpanded = false;

  bool get _allAccepted =>
      _termsAndPrivacyAccepted &&
      _intermediarySoleLiabilityAcknowledged &&
      _dpdpaPurposeAndErasureAccepted &&
      _zeroFeeAndLocationBlindnessWarranted;

  @override
  void initState() {
    super.initState();
    _termsAndPrivacyAccepted = widget.initialTermsAndPrivacyAccepted;
    _intermediarySoleLiabilityAcknowledged =
        widget.initialIntermediarySoleLiabilityAcknowledged;
    _dpdpaPurposeAndErasureAccepted =
        widget.initialDpdpaPurposeAndErasureAccepted;
    _zeroFeeAndLocationBlindnessWarranted =
        widget.initialZeroFeeAndLocationBlindnessWarranted;
  }

  static const String _corporatePrivacyPolicyText = '''
CORPORATE PRIVACY POLICY (RECRUITERS & BUSINESS PROMOTERS)
Last Updated: December 2026
Issued By: People Connect ("Data Fiduciary" / "Platform") for the Track Loved Ones Corporate Console, in compliance with the Digital Personal Data Protection Act (DPDPA), 2023, and the Information Technology Act, 2000.

1. SCOPE & PLATFORM ROLE
This Privacy Policy governs how People Connect collects, processes, and stores the personal and corporate data of authorized representatives, recruiters, and business promoters ("Corporate Users") who register to post job or business opportunities on Track Loved Ones.

Track Loved Ones operates strictly as a neutral technological intermediary under Section 79 of the Information Technology Act, 2000. We facilitate information sharing between Corporate Users and adult applicants.

2. DATA COLLECTED FROM CORPORATE USERS
We collect only the specific data necessary to establish your corporate workspace, maintain statutory audit logs, and manage platform security:

• Authorized Representative Details (Full Name, Official Email ID, Mobile Number):
  To verify SIM-bound OTP login, authenticate account ownership, and deliver platform or compliance notices.

• Corporate Entity Identifiers (Company Name, CIN / GSTIN, Registered Address):
  To establish basic workspace identity, maintain statutory intermediary records, and enable user reporting/takedown workflows.

• Opportunity Listing Content (Job descriptions, static work location text, role criteria):
  To display your posted opportunities publicly on the Adult Marketplace feed.

• Compliance & Consent Audit Logs (Timestamps, anonymized IP addresses, device OS, signed checkbox declarations):
  To maintain an immutable statutory Burden of Proof ledger under the DPDPA, 2023.

• Billing & Transaction Metadata (When commercial tiers apply):
  To process listing fees, issue GST invoices, and maintain financial compliance records.

3. STRICT DATA ISOLATION & THE CORPORATE LOCATION FIREWALL
• Zero Access to Consumer Tracking Data: Track Loved Ones is primarily a personal safety utility. Corporate Users are structurally sandboxed from the consumer location layer. You have zero access, visibility, or entitlement to any user's real-time GPS coordinates, historical location logs, or private family circles.
• No Behavioral Profiling: We do not share platform-wide user analytics or browsing habits with Corporate Users.

4. TRANSFER OF APPLICANT DATA & INDEPENDENT FIDUCIARY STATUS
• Manual Push Only: Applicant details (Name, Mobile Number, Email Address, and Resume) are transmitted to your Corporate Console only when an adult applicant manually taps "Apply" on your listing.
• Shift of Legal Liability: The moment an applicant's data packet is delivered to your workspace or inbox, your organization becomes an independent Data Fiduciary under the DPDPA, 2023. People Connect exercises zero control over, and holds zero liability for, how your organization stores, processes, or secures candidate data after transmission.

5. DATA RETENTION & STATUTORY ERASURE (CASCADE DELETION)
• Corporate Account Retention: Your corporate profile and active listings remain stored until you delete your account or your workspace is terminated for policy violations. Statutory compliance and consent logs are retained as required by Indian law.
• Mandatory Candidate Erasure Cascade: If an applicant withdraws their application or deletes their Track Loved Ones account, our system triggers an automated erasure notice to your Corporate Console. Upon receiving this notice, you are legally obligated to immediately and permanently purge all local copies of that applicant's resume, contact details, and communication logs from your internal systems.

6. DATA STORAGE & SECURITY
Corporate account records and compliance logs are processed and stored on secure global cloud infrastructure in compliance with Section 7 of the DPDPA, 2023, utilizing encryption in transit and at rest.

7. CORPORATE DATA RIGHTS & GRIEVANCE REDRESSAL
Authorized representatives may request access to, correction of, or erasure of their corporate account details (subject to statutory log retention rules) by contacting our designated officer:

• Grievance Officer: Amit Shardne
• Email: privacy@tracklovedones.com
• Resolution Timeline: All statutory requests are acknowledged promptly and resolved within 30 days. Unresolved disputes may be escalated to the Data Protection Board of India (DPBI).
''';

  static const String _corporateTermsOfUseText = '''
CORPORATE TERMS OF USE (RECRUITERS & BUSINESS PROMOTERS)
Last Updated: December 2026
Governing Entity: People Connect ("Platform") | Application: Track Loved Ones

By creating a Corporate Console account, verifying your credentials, or publishing a listing on Track Loved Ones, you ("Corporate User" / "Company") agree to be legally bound by these Terms of Use.

1. INTERMEDIARY STATUS & NO AUTHENTICATION GUARANTEE (IT ACT SEC. 79)
• Strict Conduit Role: Track Loved Ones acts exclusively as a technological intermediary and passive information conduit under Section 79 of the Information Technology Act, 2000.
• No Verification or Endorsement: The Platform does not authenticate, pre-screen, audit, or guarantee the legal standing, financial stability, workplace safety, or bona fide nature of any registered company, recruiter, or business promoter. Submitting a CIN, GSTIN, or corporate email does not constitute an endorsement or certification by People Connect.
• Sole Corporate Liability: The Corporate User retains 100% sole legal, civil, and penal liability for the accuracy, legality, and authenticity of its corporate identity and every listing it publishes. People Connect disclaims all liability for disputes, fraud, misrepresentation, or damages arising between a Corporate User and any applicant.

2. NO EMPLOYMENT, AGENCY, OR PARTNERSHIP RELATIONSHIP
Registering a corporate workspace, paying listing fees, or receiving applications through Track Loved Ones does not create an employer-employee relationship, labor-contractor arrangement, joint venture, partnership, or agency between People Connect and the Corporate User, nor between People Connect and any job applicant. People Connect is neither an employer nor a recruitment agency.

3. MANDATORY COMPLIANCE & RECRUITMENT RULES
Every Corporate User warrants and covenants that:
1. Bona Fide Opportunities Only: Every listing represents a genuine, active job or legitimate business opportunity. Posting listings solely to harvest resumes, build marketing databases, or resell personal data is strictly prohibited.
2. Zero Fee Prohibition: You shall never demand any registration fee, security deposit, training fee, interview charge, or device payment from any applicant at any stage.
3. Purpose Limitation (DPDPA Sec. 6): Applicant data received through the Platform shall be processed strictly to evaluate the candidate for the specific opportunity applied for.
4. Prohibition on Surveillance & Location Solicitation: You shall never attempt to access, solicit, or require live GPS coordinates, tracking links, or continuous location monitoring from applicants via job descriptions, external links, or interviews. Work locations must be entered strictly as static text.
5. Adult Applicants Only: The Corporate Marketplace is restricted to users aged 18 and above. You shall not post opportunities targeting minors or violating Indian child labor laws.

4. TAKEDOWN, QUARANTINE & ACCOUNT TERMINATION
To preserve Intermediary Safe Harbour compliance, Track Loved Ones enforces an automated and manual abuse-reporting system:
• Automated Quarantine: If any listing receives multiple unique user reports flagging potential fraud, fee demands, or unauthorized location requests, the Platform reserves the right to automatically hide (quarantine) the listing immediately without prior notice pending compliance review.
• Permanent Ban & Legal Reporting: If a Corporate User breaches these Terms, People Connect may permanently terminate the workspace without refund, purge all active posts, and preserve account/IP logs for disclosure to law enforcement or statutory authorities.

5. INDEMNIFICATION
You agree to defend, indemnify, and hold harmless People Connect, its founders, employees, and Grievance Officer from and against any claims, regulatory penalties (including under the DPDPA, 2023), damages, legal fees, or liabilities arising out of:
• Your misrepresentation of corporate identity or listing details.
• Your misuse, breach, or unauthorized retention of applicant personal data.
• Any employment, contractual, or financial dispute between your organization and an applicant.

6. COMMERCIAL TERMS & PRICING MODIFICATIONS
• Fee Structure: Posting opportunities is currently offered free of charge, subject to future introduction of paid verification tiers, subscription packages, or per-post fees.
• Advance Notice: Corporate Users will receive at least 30 days' advance notice via their registered email before any commercial pricing changes take effect. All paid fees are non-refundable if an account is terminated due to policy violations.

7. STATUTORY GRIEVANCE REDRESSAL & GOVERNING LAW
• Grievance Officer: Amit Shardne (privacy@tracklovedones.com) — Statutory complaints and takedown appeals are resolved within 30 days.
• Governing Law & Jurisdiction: These Terms are governed by the laws of India. Any legal disputes arising out of corporate use of the Platform shall be subject to the exclusive jurisdiction of the competent courts in Faridabad, Haryana, India.
''';

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 20.h),
      child: Center(
        child: Container(
          constraints: BoxConstraints(maxWidth: 560.w, maxHeight: 740.h),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0F3D38), Color(0xFF0A2E2A), Color(0xFF051C19)],
            ),
            borderRadius: BorderRadius.circular(20.r),
            border: Border.all(
              color: const Color(0xFFD4AF37).withValues(alpha: 0.35),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.6),
                blurRadius: 24,
                spreadRadius: 2,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(20.r),
                  ),
                  border: Border(
                    bottom: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(8.r),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD4AF37).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.business_center_rounded,
                        color: const Color(0xFFD4AF37),
                        size: 20.sp,
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ACTIVATE YOUR CORPORATE WORKSPACE',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5.sp,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.3,
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'Corporate Privacy Policy & Terms of Use (DPDPA 2023 • IT Act Sec. 79)',
                            style: TextStyle(
                              color: const Color(0xFF00E676),
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close,
                        color: Colors.white70,
                        size: 22.sp,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Document Switcher Tabs (Corporate Privacy Policy / Corporate Terms of Use)
              Container(
                padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildPolicyTab(
                        label: 'Corporate Privacy Policy',
                        isSelected: _selectedTabIndex == 0,
                        onTap: () => setState(() => _selectedTabIndex = 0),
                      ),
                    ),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: _buildPolicyTab(
                        label: 'Corporate Terms of Use',
                        isSelected: _selectedTabIndex == 1,
                        onTap: () => setState(() => _selectedTabIndex = 1),
                      ),
                    ),
                  ],
                ),
              ),

              // Policy / Terms Document Viewer (Compact preview by default, expands on View More)
              if (_isPolicyExpanded)
                Expanded(
                  flex: 4,
                  child: Container(
                    margin: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 6.h),
                    padding: EdgeInsets.fromLTRB(12.r, 12.r, 12.r, 8.r),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(10.r),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: RawScrollbar(
                            thumbColor: const Color(
                              0xFFD4AF37,
                            ).withValues(alpha: 0.6),
                            radius: Radius.circular(6.r),
                            thickness: 4.w,
                            thumbVisibility: true,
                            child: SingleChildScrollView(
                              physics: const BouncingScrollPhysics(),
                              padding: EdgeInsets.only(right: 8.w),
                              child: Text(
                                _selectedTabIndex == 0
                                    ? _corporatePrivacyPolicyText
                                    : _corporateTermsOfUseText,
                                style: TextStyle(
                                  fontSize: 11.5.sp,
                                  height: 1.48,
                                  color: Colors.white.withValues(alpha: 0.88),
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 6.h),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _buildViewMoreButton(),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Container(
                  margin: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 4.h),
                  padding: EdgeInsets.fromLTRB(10.r, 8.r, 10.r, 6.r),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _selectedTabIndex == 0
                            ? _corporatePrivacyPolicyText
                            : _corporateTermsOfUseText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.sp,
                          height: 1.38,
                          color: Colors.white.withValues(alpha: 0.88),
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Align(
                        alignment: Alignment.centerRight,
                        child: _buildViewMoreButton(),
                      ),
                    ],
                  ),
                ),

              // 4 Required Unbundled Corporate Checkboxes
              Flexible(
                fit: _isPolicyExpanded ? FlexFit.tight : FlexFit.loose,
                flex: _isPolicyExpanded ? 5 : 1,
                child: Container(
                  margin: EdgeInsets.symmetric(horizontal: 14.w),
                  child: RawScrollbar(
                    thumbColor: const Color(0xFFD4AF37).withValues(alpha: 0.5),
                    radius: Radius.circular(6.r),
                    thickness: 3.w,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: EdgeInsets.only(right: 4.w, bottom: 4.h),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 4.w,
                              vertical: 4.h,
                            ),
                            child: Text(
                              'Before posting opportunities, review and confirm your statutory obligations as an independent employer/promoter on our intermediary platform:',
                              style: TextStyle(
                                color: const Color(0xFFE6C567),
                                fontSize: 10.5.sp,
                                fontWeight: FontWeight.w500,
                                height: 1.3,
                              ),
                            ),
                          ),
                          _buildConsentCheckbox(
                            title:
                                '1. Corporate Terms & Privacy Agreement (Required)',
                            description:
                                'I confirm that I am an authorized representative of this business entity and agree to the Corporate Terms of Use and Corporate Privacy Policy.',
                            value: _termsAndPrivacyAccepted,
                            onChanged: (val) => setState(
                              () => _termsAndPrivacyAccepted = val ?? false,
                            ),
                          ),
                          _buildConsentCheckbox(
                            title:
                                '2. Intermediary Status & Sole Liability (IT Act Sec. 79) (Required)',
                            description:
                                'I acknowledge that Track Loved Ones acts strictly as a passive technology intermediary, does not authenticate or endorse corporate listings, and bears zero liability for hiring disputes or employment relationships. My organization accepts 100% sole legal responsibility for all posts.',
                            value: _intermediarySoleLiabilityAcknowledged,
                            onChanged: (val) => setState(
                              () => _intermediarySoleLiabilityAcknowledged =
                                  val ?? false,
                            ),
                          ),
                          _buildConsentCheckbox(
                            title:
                                '3. Applicant Data Purpose & Cascade Erasure (DPDPA, 2023) (Required)',
                            description:
                                'I agree to process candidate resumes and contact details strictly for evaluating active applications, and I commit to immediately deleting all local candidate records upon receiving a platform erasure notice.',
                            value: _dpdpaPurposeAndErasureAccepted,
                            onChanged: (val) => setState(
                              () => _dpdpaPurposeAndErasureAccepted =
                                  val ?? false,
                            ),
                          ),
                          _buildConsentCheckbox(
                            title:
                                '4. Zero-Fee & Location Blindness Mandate (Required)',
                            description:
                                'I warrant that we will never charge applicants any fees or deposits, and I acknowledge that our workspace is permanently blocked from accessing users\' real-time GPS location data or private safety circles.',
                            value: _zeroFeeAndLocationBlindnessWarranted,
                            onChanged: (val) => setState(
                              () => _zeroFeeAndLocationBlindnessWarranted =
                                  val ?? false,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Bottom CTA Row
              Padding(
                padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 14.h),
                child: Row(
                  children: [
                    Expanded(
                      flex: 1,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.symmetric(vertical: 12.h),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                        ),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      flex: 2,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: _allAccepted
                              ? const LinearGradient(
                                  colors: [
                                    Color(0xFFE6C567),
                                    Color(0xFFC5A038),
                                  ],
                                )
                              : null,
                          color: _allAccepted
                              ? null
                              : Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        child: ElevatedButton(
                          onPressed: _allAccepted
                              ? () {
                                  Navigator.pop(
                                    context,
                                    CorporateConsentResult(
                                      agreed: true,
                                      termsAndPrivacyAccepted:
                                          _termsAndPrivacyAccepted,
                                      intermediarySoleLiabilityAcknowledged:
                                          _intermediarySoleLiabilityAcknowledged,
                                      dpdpaPurposeAndErasureAccepted:
                                          _dpdpaPurposeAndErasureAccepted,
                                      zeroFeeAndLocationBlindnessWarranted:
                                          _zeroFeeAndLocationBlindnessWarranted,
                                    ),
                                  );
                                }
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            disabledForegroundColor: Colors.white38,
                            padding: EdgeInsets.symmetric(
                              vertical: 10.h,
                              horizontal: 8.w,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10.r),
                            ),
                          ),
                          child: Text(
                            'CREATE CORPORATE WORKSPACE & ACCEPT OBLIGATIONS',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.sp,
                              color: _allAccepted
                                  ? Colors.black87
                                  : Colors.white38,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildViewMoreButton() {
    return InkWell(
      onTap: () => setState(() => _isPolicyExpanded = !_isPolicyExpanded),
      borderRadius: BorderRadius.circular(20.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
        decoration: BoxDecoration(
          color: const Color(0xFFD4AF37).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(
            color: const Color(0xFFD4AF37).withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _isPolicyExpanded ? 'View Less' : 'View More',
              style: TextStyle(
                color: const Color(0xFFE6C567),
                fontSize: 11.sp,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(width: 2.w),
            Icon(
              _isPolicyExpanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              color: const Color(0xFFE6C567),
              size: 15.sp,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPolicyTab({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 8.w),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFFD4AF37).withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(8.r),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFD4AF37)
                : Colors.white.withValues(alpha: 0.12),
            width: 1,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.sp,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? const Color(0xFFE6C567) : Colors.white70,
          ),
        ),
      ),
    );
  }

  Widget _buildConsentCheckbox({
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: 6.h),
      decoration: BoxDecoration(
        color: value
            ? const Color(0xFF00E676).withValues(alpha: 0.08)
            : Colors.red.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(
          color: value
              ? const Color(0xFF00E676).withValues(alpha: 0.4)
              : Colors.red.withValues(alpha: 0.22),
          width: 1,
        ),
      ),
      child: CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 11.sp,
            fontWeight: FontWeight.w700,
            color: value ? Colors.white : const Color(0xFFFFB74D),
          ),
        ),
        subtitle: Padding(
          padding: EdgeInsets.only(top: 2.h),
          child: Text(
            description,
            style: TextStyle(
              fontSize: 10.sp,
              color: Colors.white70,
              height: 1.3,
            ),
          ),
        ),
        value: value,
        activeColor: const Color(0xFF00E676),
        checkColor: Colors.black,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.5)),
        onChanged: onChanged,
        controlAffinity: ListTileControlAffinity.leading,
      ),
    );
  }
}
