import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

enum LegalDocumentType { privacyPolicy, termsAndConditions }

class LegalDocumentSection {
  const LegalDocumentSection(this.title, this.paragraphs);

  final String title;
  final List<String> paragraphs;
}

extension LegalDocumentTypeContent on LegalDocumentType {
  String get title => switch (this) {
    LegalDocumentType.privacyPolicy => 'Privacy Policy',
    LegalDocumentType.termsAndConditions => 'Terms & Conditions',
  };

  List<LegalDocumentSection> get sections => switch (this) {
    LegalDocumentType.privacyPolicy => _privacyPolicySections,
    LegalDocumentType.termsAndConditions => _termsAndConditionsSections,
  };
}

class LegalDocumentsScreen extends StatelessWidget {
  const LegalDocumentsScreen({super.key, required this.document});

  final LegalDocumentType document;

  static const _lastUpdated = 'December 10, 2026';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(document.title)),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Text(
          'ARIDOCS',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Last updated: $_lastUpdated',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        for (final section in document.sections) ...[
          Text(
            section.title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (final paragraph in section.paragraphs) ...[
            Text(
              paragraph,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.5,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 10),
        ],
      ],
    ),
  );
}

const List<LegalDocumentSection> _privacyPolicySections = [
  LegalDocumentSection('About this policy', [
    'This policy explains how ARIDOCS handles information when you sign in to and use the app. ARIDOCS is an organization-provided document and data-flow management service. Your employer or organization generally controls the account and business records it manages through the service.',
  ]),
  LegalDocumentSection('Information the app handles', [
    'Account and profile information may include your name, email address, employee identifier, mobile number, role, branch, and department.',
    'Authentication information includes the email address and password you enter at sign-in. The app sends these to the configured ARIDOCS authentication service. The service returns authentication tokens that the app uses for authorized requests during your session.',
    'If you choose Remember me, the app stores your email address and password in platform-secure storage on this device so they can be filled in the next time you sign in. You can remove them by turning off Remember me.',
    'Business information includes documents and files you upload or view, document metadata, and actions needed to provide document management, reports, and account features.',
    'When you use OCR search, your search text and identifiers for the selected documents are sent to the OCR service. When you use the chatbot, the message you submit is sent to the chatbot service. QR codes are read to identify documents when you use QR search.',
  ]),
  LegalDocumentSection('How information is used and shared', [
    'Information is used to authenticate you, apply your organization’s role permissions, provide document and profile features, process searches and reports, and respond to support requests.',
    'Information is sent to the ARIDOCS services configured for your organization. The chatbot and OCR features send the inputs described above to their respective configured services. Your organization and its authorized administrators may access information under their own policies and access controls.',
    'The app does not sell personal information or use it for advertising. This statement does not describe any separate processing performed by your organization or its service providers; ask your organization for details about its retention, hosting, and disclosures.',
  ]),
  LegalDocumentSection('Camera, files, and device information', [
    'Camera access is used when you choose QR code scanning. The app uses the scan to identify a document; camera access is not needed for ordinary sign-in or browsing. You can deny camera access and use other available search options.',
    'File access is used when you select documents or images to upload or search. The selected files and related metadata are sent to the relevant service when you submit the action.',
    'The app includes a configured device identifier in certain account-service requests. It does not request location or contacts for its core features.',
  ]),
  LegalDocumentSection('Retention, deletion, and your choices', [
    'The app does not provide a self-service account deletion feature. Your organization manages account access and determines how long account and business records are retained. Contact your organization’s administrator to request access, correction, or deletion where applicable, or to close your account.',
    'You can manage camera permission through your device settings. Uninstalling the app removes the app from your device but does not delete records already held by your organization or its services.',
  ]),
  LegalDocumentSection('Security and network connections', [
    'The current app configuration sends sign-in credentials and other service requests over HTTP rather than HTTPS. HTTP does not encrypt data in transit. Do not publish or use this configuration with real account credentials or sensitive documents until the service endpoints use HTTPS and the connection has been verified secure.',
    'No method of transmission or storage is completely secure. Your organization is responsible for its service configuration and access controls. Report suspected unauthorized access promptly to your organization’s administrator.',
  ]),
  LegalDocumentSection('Children and policy changes', [
    'ARIDOCS is intended for use by authorized organization members, not children. We do not knowingly design the app to collect information from children.',
    'This policy may be updated when the app or its data practices change. The latest version should be made available with the app and on the publisher’s public policy page.',
  ]),
  LegalDocumentSection('Contact', [
    'For questions about an account or business records, contact your organization’s administrator. For questions about the app itself, use the developer contact information shown on its Google Play listing.',
  ]),
];

const List<LegalDocumentSection> _termsAndConditionsSections = [
  LegalDocumentSection('Acceptance and access', [
    'These terms apply to your use of ARIDOCS, an organization-provided document and data-flow management app. By using the app, you agree to these terms and any applicable policies issued by the organization that gave you access. If you do not agree, do not use the app and contact your organization.',
    'You may use ARIDOCS only with an account authorized by your organization and within the roles and permissions assigned to you.',
  ]),
  LegalDocumentSection('Your account and responsibilities', [
    'Keep your sign-in credentials confidential, use a strong password, and notify your organization promptly if you suspect that your account or device has been compromised. You are responsible for activity performed using your account, subject to applicable law.',
    'Keep account and profile information accurate. Do not bypass role restrictions, share credentials, interfere with the service, or use the app to violate law, another person’s rights, or your organization’s policies.',
  ]),
  LegalDocumentSection('Documents and acceptable use', [
    'You and your organization remain responsible for the documents and information submitted through ARIDOCS. You must have the rights and authorization needed to upload, view, share, or otherwise process that information.',
    'Do not upload unlawful, malicious, or unauthorized content, or use the service to gain access to data outside your permissions. Follow your organization’s retention, confidentiality, and records-management requirements.',
  ]),
  LegalDocumentSection('Service availability and changes', [
    'Features depend on your organization’s account, network, and configured services. The app or connected services may be unavailable, changed, or discontinued for maintenance, security, operational, or legal reasons. We do not guarantee uninterrupted or error-free availability.',
    'Your organization may change your permissions or disable your account. Contact its administrator for access issues, account closure, or requests concerning documents.',
  ]),
  LegalDocumentSection('Intellectual property', [
    'The app and its design are owned by or licensed to their respective rights holders. These terms grant you a limited, non-exclusive, non-transferable right to use the app for your organization’s authorized business purposes. No other rights are transferred.',
  ]),
  LegalDocumentSection('Third-party and organization services', [
    'ARIDOCS connects to services configured by the publisher or your organization, including authentication, document, OCR, and chatbot services. Those services may be subject to separate terms and privacy practices. Your organization’s policies govern its use of business records and your work account.',
  ]),
  LegalDocumentSection('Disclaimer and limits', [
    'To the extent permitted by law, ARIDOCS is provided “as is” and “as available,” without warranties that the service will be uninterrupted, secure, or error-free. Nothing in these terms excludes rights or remedies that cannot legally be excluded.',
    'To the extent permitted by law, the app publisher is not liable for indirect or consequential loss arising from use of the app. These terms do not limit liability that cannot legally be limited.',
  ]),
  LegalDocumentSection('Suspension, termination, and changes to these terms', [
    'Access may be suspended or terminated by your organization or the publisher where necessary for security, misuse, legal compliance, or service operations. You may stop using the app at any time; contact your organization to close your account and address retained records.',
    'These terms may be updated as the app changes. Continued use after updated terms are made available means you accept them to the extent permitted by law.',
  ]),
  LegalDocumentSection('Governing rules and contact', [
    'Any governing law or dispute process applicable to your use may be specified in your organization’s agreement or policies and is subject to mandatory local law. These terms do not select a jurisdiction.',
    'For account, access, or document questions, contact your organization’s administrator. For app-related questions, use the developer contact information shown on the Google Play listing.',
  ]),
];
