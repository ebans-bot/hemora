// Modèles Dart miroir des DTO Go (server/internal/model et api/dto.go).
// Les champs inconnus sont ignorés : le serveur peut évoluer sans casser le client.

import 'protocol_helpers.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.phone,
    required this.role,
    required this.fullName,
    required this.status,
    this.createdAt,
  });

  final String id;
  final String phone;
  final String role;
  final String fullName;
  final String status;
  final DateTime? createdAt;

  /// Deux rôles seulement (docs/modifications-v2.md, D1).
  bool get isClient => role == 'client';
  bool get isHospital => role == 'hospital';

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: str(json['id']),
    phone: str(json['phone']),
    role: str(json['role']),
    fullName: str(json['full_name']),
    status: str(json['status']),
    createdAt: date(json['created_at']),
  );
}

class DonorProfile {
  const DonorProfile({
    required this.userId,
    required this.bloodGroup,
    required this.rh,
    required this.available,
    required this.totalDonations,
    required this.lat,
    required this.lng,
    this.birthDate,
    this.weightKg = 0,
    this.city = '',
    this.lastDonationAt,
    this.eligibleAt,
    this.analysesLocked = false,
    this.phone = '',
    this.fullName = '',
    this.validatedByQR = false,
    this.preferredCenter = '',
  });

  final String userId;
  final String bloodGroup;
  final String rh;
  final bool available;
  final int totalDonations;
  final double lat;
  final double lng;
  final DateTime? birthDate;
  final double weightKg;
  final String city;
  final DateTime? lastDonationAt;
  final DateTime? eligibleAt;
  final bool analysesLocked;
  final String phone;
  final String fullName;
  final bool validatedByQR;
  final String preferredCenter;

  String get group => '$bloodGroup$rh';

  bool get isEligible {
    final at = eligibleAt;
    return at == null || !at.isAfter(DateTime.now());
  }

  factory DonorProfile.fromJson(Map<String, dynamic> json) => DonorProfile(
    userId: str(json['user_id']),
    bloodGroup: str(json['blood_group']),
    rh: str(json['rh']),
    available: boolean(json['available']),
    totalDonations: integer(json['total_donations']),
    lat: number(json['lat']),
    lng: number(json['lng']),
    birthDate: date(json['birth_date']),
    weightKg: number(json['weight_kg']),
    city: str(json['city']),
    lastDonationAt: date(json['last_donation_at']),
    eligibleAt: date(json['eligible_at']),
    analysesLocked: boolean(json['analyses_locked']),
    phone: str(json['phone']),
    fullName: str(json['full_name']),
    validatedByQR: boolean(json['validated_by_qr']),
    preferredCenter: str(json['preferred_center']),
  );
}

class Hospital {
  const Hospital({
    required this.id,
    required this.name,
    required this.city,
    required this.address,
    required this.phone,
    required this.lat,
    required this.lng,
    required this.description,
    required this.specialties,
    required this.programs,
    required this.openHours,
    required this.validated,
    this.qrToken = '',
  });

  final String id;
  final String name;
  final String city;
  final String address;
  final String phone;
  final double lat;
  final double lng;
  final String description;
  final List<String> specialties;
  final List<String> programs;
  final String openHours;
  final bool validated;
  final String qrToken;

  factory Hospital.fromJson(Map<String, dynamic> json) => Hospital(
    id: str(json['id']),
    name: str(json['name']),
    city: str(json['city']),
    address: str(json['address']),
    phone: str(json['phone']),
    lat: number(json['lat']),
    lng: number(json['lng']),
    description: str(json['description']),
    specialties: strings(json['specialties']),
    programs: strings(json['programs']),
    openHours: str(json['open_hours']),
    validated: boolean(json['validated']),
    qrToken: str(json['qr_token']),
  );
}

class StockItem {
  const StockItem({
    required this.hospitalId,
    required this.hospital,
    required this.bloodGroup,
    required this.rh,
    required this.units,
    required this.lowLevel,
    this.updatedAt,
  });

  final String hospitalId;
  final String hospital;
  final String bloodGroup;
  final String rh;
  final int units;
  final bool lowLevel;
  final DateTime? updatedAt;

  String get group => '$bloodGroup$rh';

  factory StockItem.fromJson(Map<String, dynamic> json) => StockItem(
    hospitalId: str(json['hospital_id']),
    hospital: str(json['hospital']),
    bloodGroup: str(json['blood_group']),
    rh: str(json['rh']),
    units: integer(json['units']),
    lowLevel: boolean(json['low_level']),
    updatedAt: date(json['updated_at']),
  );
}

class BloodRequest {
  const BloodRequest({
    required this.id,
    required this.hospitalId,
    required this.hospital,
    required this.createdBy,
    required this.bloodGroup,
    required this.rh,
    required this.units,
    required this.urgency,
    required this.status,
    required this.note,
    required this.radiusKm,
    required this.tier,
    required this.accepted,
    required this.patientId,
    required this.patientName,
    this.createdAt,
    this.updatedAt,
    this.closedAt,
  });

  final String id;
  final String hospitalId;
  final String hospital;
  final String createdBy;
  final String bloodGroup;
  final String rh;
  final int units;
  final String urgency;
  final String status;
  final String note;
  final double radiusKm;
  final int tier;
  final int accepted;
  final String patientId;
  final String patientName;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? closedAt;

  String get group => '$bloodGroup$rh';
  bool get isActive => status == 'searching' || status == 'donor_found';

  factory BloodRequest.fromJson(Map<String, dynamic> json) => BloodRequest(
    id: str(json['id']),
    hospitalId: str(json['hospital_id']),
    hospital: str(json['hospital']),
    createdBy: str(json['created_by']),
    bloodGroup: str(json['blood_group']),
    rh: str(json['rh']),
    units: integer(json['units']),
    urgency: str(json['urgency']),
    status: str(json['status']),
    note: str(json['note']),
    radiusKm: number(json['radius_km']),
    tier: integer(json['tier']),
    accepted: integer(json['accepted']),
    patientId: str(json['patient_id']),
    patientName: str(json['patient_name']),
    createdAt: date(json['created_at']),
    updatedAt: date(json['updated_at']),
    closedAt: date(json['closed_at']),
  );
}

class AlertOffer {
  const AlertOffer({
    required this.id,
    required this.requestId,
    required this.donorId,
    required this.tier,
    required this.radiusKm,
    required this.channel,
    required this.status,
    this.sentAt,
    this.remindedAt,
    this.respondedAt,
  });

  final String id;
  final String requestId;
  final String donorId;
  final int tier;
  final double radiusKm;
  final String channel;
  final String status;
  final DateTime? sentAt;
  final DateTime? remindedAt;
  final DateTime? respondedAt;

  factory AlertOffer.fromJson(Map<String, dynamic> json) => AlertOffer(
    id: str(json['id']),
    requestId: str(json['request_id']),
    donorId: str(json['donor_id']),
    tier: integer(json['tier']),
    radiusKm: number(json['radius_km']),
    channel: str(json['channel']),
    status: str(json['status']),
    sentAt: date(json['sent_at']),
    remindedAt: date(json['reminded_at']),
    respondedAt: date(json['responded_at']),
  );
}

class OfferView {
  const OfferView({
    required this.offer,
    required this.request,
    required this.hospital,
    required this.distanceKm,
    this.donor,
  });

  final AlertOffer offer;
  final BloodRequest request;
  final Hospital hospital;
  final double distanceKm;
  final DonorProfile? donor;

  /// Vrai tant que le client n'a pas répondu : la carte propose alors les deux
  /// réponses, sinon elle affiche l'état de l'offre.
  bool get isAwaitingReply => offer.status == 'sent';

  factory OfferView.fromJson(Map<String, dynamic> json) => OfferView(
    offer: AlertOffer.fromJson(asMap(json['offer'])),
    request: BloodRequest.fromJson(asMap(json['request'])),
    hospital: Hospital.fromJson(asMap(json['hospital'])),
    distanceKm: number(json['distance_km']),
    donor: json['donor'] == null
        ? null
        : DonorProfile.fromJson(asMap(json['donor'])),
  );
}

class Appointment {
  const Appointment({
    required this.id,
    required this.donorId,
    required this.donorName,
    required this.hospitalId,
    required this.hospital,
    required this.scheduledAt,
    required this.status,
    required this.earlyWarning,
    this.note = '',
    this.proposalId = '',
    this.createdAt,
  });

  final String id;
  final String donorId;
  final String donorName;
  final String hospitalId;
  final String hospital;
  final DateTime? scheduledAt;
  final String status;
  final bool earlyWarning;

  /// Colonne `appointments.note` : message du client au centre.
  final String note;

  /// Colonne `appointments.proposal_id` : proposition acceptée d'origine.
  final String proposalId;
  final DateTime? createdAt;

  factory Appointment.fromJson(Map<String, dynamic> json) => Appointment(
    id: str(json['id']),
    donorId: str(json['donor_id']),
    donorName: str(json['donor_name']),
    hospitalId: str(json['hospital_id']),
    hospital: str(json['hospital']),
    scheduledAt: date(json['scheduled_at']),
    status: str(json['status']),
    earlyWarning: boolean(json['early_warning']),
    note: str(json['note']),
    proposalId: str(json['proposal_id']),
    createdAt: date(json['created_at']),
  );
}

class Donation {
  const Donation({
    required this.id,
    required this.donorId,
    required this.hospitalId,
    required this.bloodGroup,
    required this.rh,
    this.donatedAt,
    this.appointmentId = '',
    this.status = '',
  });

  final String id;
  final String donorId;
  final String hospitalId;
  final String bloodGroup;
  final String rh;
  final DateTime? donatedAt;
  final String appointmentId;
  final String status;

  String get group => '$bloodGroup$rh';

  factory Donation.fromJson(Map<String, dynamic> json) => Donation(
    id: str(json['id']),
    donorId: str(json['donor_id']),
    hospitalId: str(json['hospital_id']),
    bloodGroup: str(json['blood_group']),
    rh: str(json['rh']),
    donatedAt: date(json['donated_at']),
    appointmentId: str(json['appointment_id']),
    status: str(json['status']),
  );
}

class TestResult {
  const TestResult({
    required this.id,
    required this.hospitalId,
    required this.hiv,
    required this.hepatitisB,
    required this.hepatitisC,
    required this.syphilis,
    required this.malaria,
    required this.hemoglobin,
    required this.notes,
    this.donatedAt,
    this.createdAt,
  });

  final String id;
  final String hospitalId;
  final String hiv;
  final String hepatitisB;
  final String hepatitisC;
  final String syphilis;
  final String malaria;
  final double hemoglobin;
  final String notes;
  final DateTime? donatedAt;
  final DateTime? createdAt;

  factory TestResult.fromJson(Map<String, dynamic> json) => TestResult(
    id: str(json['id']),
    hospitalId: str(json['hospital_id']),
    hiv: str(json['hiv']),
    hepatitisB: str(json['hepatitis_b']),
    hepatitisC: str(json['hepatitis_c']),
    syphilis: str(json['syphilis']),
    malaria: str(json['malaria']),
    hemoglobin: number(json['hemoglobin']),
    notes: str(json['notes']),
    donatedAt: date(json['donated_at']),
    createdAt: date(json['created_at']),
  );
}

class Campaign {
  const Campaign({
    required this.id,
    required this.hospitalId,
    required this.hospital,
    required this.title,
    required this.theme,
    required this.audience,
    required this.description,
    required this.location,
    required this.freeScreening,
    this.imageUrl = '',
    this.proposalId = '',
    this.startsAt,
    this.endsAt,
    this.createdAt,
  });

  final String id;
  final String hospitalId;
  final String hospital;
  final String title;
  final String theme;
  final List<String> audience;
  final String description;
  final String location;
  final bool freeScreening;

  /// Colonne `campaigns.image_url` : l'affiche publiée par le centre.
  final String imageUrl;

  /// Colonne `campaigns.proposal_id` : proposition de collecte acceptée.
  final String proposalId;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final DateTime? createdAt;

  factory Campaign.fromJson(Map<String, dynamic> json) => Campaign(
    id: str(json['id']),
    hospitalId: str(json['hospital_id']),
    hospital: str(json['hospital']),
    title: str(json['title']),
    theme: str(json['theme']),
    audience: strings(json['audience']),
    description: str(json['description']),
    location: str(json['location']),
    freeScreening: boolean(json['free_screening']),
    imageUrl: str(json['image_url']),
    proposalId: str(json['proposal_id']),
    startsAt: date(json['starts_at']),
    endsAt: date(json['ends_at']),
    createdAt: date(json['created_at']),
  );
}

class QuizTheme {
  const QuizTheme({
    required this.id,
    required this.title,
    required this.description,
  });

  final String id;
  final String title;
  final String description;

  factory QuizTheme.fromJson(Map<String, dynamic> json) => QuizTheme(
    id: str(json['id']),
    title: str(json['title']),
    description: str(json['description']),
  );
}

class QuizOption {
  const QuizOption({required this.id, required this.label});

  final String id;
  final String label;

  factory QuizOption.fromJson(Map<String, dynamic> json) =>
      QuizOption(id: str(json['id']), label: str(json['label']));
}

class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.prompt,
    required this.explanation,
    required this.options,
  });

  final String id;
  final String prompt;
  final String explanation;
  final List<QuizOption> options;

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
    id: str(json['id']),
    prompt: str(json['prompt']),
    explanation: str(json['explanation']),
    options: asMapList(json['options']).map(QuizOption.fromJson).toList(),
  );
}

class QuizSubmission {
  const QuizSubmission({required this.questionId, required this.optionId});

  final String questionId;
  final String optionId;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'question_id': questionId,
    'option_id': optionId,
  };
}

class QuizResultLine {
  const QuizResultLine({
    required this.questionId,
    required this.correct,
    required this.correctOption,
    required this.yourOption,
    required this.explanation,
  });

  final String questionId;
  final bool correct;
  final String correctOption;
  final String yourOption;
  final String explanation;

  factory QuizResultLine.fromJson(Map<String, dynamic> json) => QuizResultLine(
    questionId: str(json['question_id']),
    correct: boolean(json['correct']),
    correctOption: str(json['correct_option']),
    yourOption: str(json['your_option']),
    explanation: str(json['explanation']),
  );
}

class QuizAttempt {
  const QuizAttempt({
    required this.id,
    required this.theme,
    required this.score,
    required this.total,
    required this.passed,
    required this.lines,
    this.createdAt,
  });

  final String id;
  final String theme;
  final int score;
  final int total;
  final bool passed;
  final List<QuizResultLine> lines;
  final DateTime? createdAt;

  factory QuizAttempt.fromJson(Map<String, dynamic> json) => QuizAttempt(
    id: str(json['id']),
    theme: str(json['theme']),
    score: integer(json['score']),
    total: integer(json['total']),
    passed: boolean(json['passed']),
    lines: asMapList(json['lines']).map(QuizResultLine.fromJson).toList(),
    createdAt: date(json['created_at']),
  );
}

class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.body,
    this.imageUrl = '',
  });

  final String id;
  final String title;
  final String body;

  /// Colonne `lessons.image_url` : illustration de la leçon.
  final String imageUrl;

  factory Lesson.fromJson(Map<String, dynamic> json) => Lesson(
    id: str(json['id']),
    title: str(json['title']),
    body: str(json['body']),
    imageUrl: str(json['image_url']),
  );
}

class Training {
  const Training({
    required this.id,
    required this.title,
    required this.theme,
    required this.description,
    required this.published,
    required this.completed,
    required this.lessons,
  });

  final String id;
  final String title;
  final String theme;
  final String description;
  final bool published;
  final bool completed;
  final List<Lesson> lessons;

  factory Training.fromJson(Map<String, dynamic> json) => Training(
    id: str(json['id']),
    title: str(json['title']),
    theme: str(json['theme']),
    description: str(json['description']),
    published: boolean(json['published']),
    completed: boolean(json['completed']),
    lessons: asMapList(json['lessons']).map(Lesson.fromJson).toList(),
  );
}

class Attestation {
  const Attestation({
    required this.id,
    required this.training,
    required this.reference,
    this.issuedAt,
  });

  final String id;
  final String training;
  final String reference;
  final DateTime? issuedAt;

  factory Attestation.fromJson(Map<String, dynamic> json) => Attestation(
    id: str(json['id']),
    training: str(json['training']),
    reference: str(json['reference']),
    issuedAt: date(json['issued_at']),
  );
}

class EpidemicAlert {
  const EpidemicAlert({
    required this.id,
    required this.disease,
    required this.zone,
    required this.level,
    required this.title,
    required this.body,
    required this.sourceName,
    required this.sourceUrl,
    required this.status,
    this.imageUrl = '',
    this.publishedAt,
    this.createdAt,
  });

  final String id;
  final String disease;
  final String zone;
  final String level;
  final String title;
  final String body;
  final String sourceName;
  final String sourceUrl;
  final String status;

  /// Colonne `epidemic_alerts.image_url` : visuel fourni par la source.
  final String imageUrl;
  final DateTime? publishedAt;
  final DateTime? createdAt;

  bool get isPublished => status == 'published';

  factory EpidemicAlert.fromJson(Map<String, dynamic> json) => EpidemicAlert(
    id: str(json['id']),
    disease: str(json['disease']),
    zone: str(json['zone']),
    level: str(json['level']),
    title: str(json['title']),
    body: str(json['body']),
    sourceName: str(json['source_name']),
    sourceUrl: str(json['source_url']),
    status: str(json['status']),
    imageUrl: str(json['image_url']),
    publishedAt: date(json['published_at']),
    createdAt: date(json['created_at']),
  );
}

class Child {
  const Child({
    required this.id,
    required this.guardianId,
    required this.fullName,
    required this.sex,
    this.birthDate,
    this.createdAt,
  });

  final String id;
  final String guardianId;
  final String fullName;
  final String sex;
  final DateTime? birthDate;
  final DateTime? createdAt;

  int? get ageMonths {
    final birth = birthDate;
    if (birth == null) return null;
    final now = DateTime.now();
    return (now.year - birth.year) * 12 + now.month - birth.month;
  }

  String get ageLabel {
    final months = ageMonths;
    if (months == null) return 'Âge inconnu';
    if (months < 24) return '$months mois';
    return '${months ~/ 12} ans';
  }

  factory Child.fromJson(Map<String, dynamic> json) => Child(
    id: str(json['id']),
    guardianId: str(json['guardian_id']),
    fullName: str(json['full_name']),
    sex: str(json['sex']),
    birthDate: date(json['birth_date']),
    createdAt: date(json['created_at']),
  );
}

class Vaccination {
  const Vaccination({
    required this.id,
    required this.childId,
    required this.childName,
    required this.vaccine,
    required this.doseNumber,
    required this.notes,
    this.administeredAt,
    this.nextDueAt,
    this.hospital = '',
  });

  final String id;
  final String childId;
  final String childName;
  final String vaccine;
  final int doseNumber;
  final String notes;
  final DateTime? administeredAt;
  final DateTime? nextDueAt;
  final String hospital;

  factory Vaccination.fromJson(Map<String, dynamic> json) => Vaccination(
    id: str(json['id']),
    childId: str(json['child_id']),
    childName: str(json['child_name']),
    vaccine: str(json['vaccine']),
    doseNumber: integer(json['dose_number']),
    notes: str(json['notes']),
    administeredAt: date(json['administered_at']),
    nextDueAt: date(json['next_due_at']),
    hospital: str(json['hospital']),
  );
}

class Reminder {
  const Reminder({
    required this.id,
    required this.kind,
    required this.message,
    required this.status,
    this.dueAt,
    this.sentAt,
    this.childId = '',
  });

  final String id;
  final String kind;
  final String message;
  final String status;
  final DateTime? dueAt;
  final DateTime? sentAt;
  final String childId;

  factory Reminder.fromJson(Map<String, dynamic> json) => Reminder(
    id: str(json['id']),
    kind: str(json['kind']),
    message: str(json['message']),
    status: str(json['status']),
    dueAt: date(json['due_at']),
    sentAt: date(json['sent_at']),
    childId: str(json['child_id']),
  );
}

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.read,
    this.createdAt,
  });

  final String id;
  final String kind;
  final String title;
  final String body;
  final bool read;
  final DateTime? createdAt;

  factory NotificationItem.fromJson(Map<String, dynamic> json) =>
      NotificationItem(
        id: str(json['id']),
        kind: str(json['kind']),
        title: str(json['title']),
        body: str(json['body']),
        read: boolean(json['read']),
        createdAt: date(json['created_at']),
      );
}

class Subscription {
  const Subscription({
    required this.id,
    required this.hospitalId,
    required this.hospital,
    this.createdAt,
  });

  final String id;
  final String hospitalId;
  final String hospital;
  final DateTime? createdAt;

  factory Subscription.fromJson(Map<String, dynamic> json) => Subscription(
    id: str(json['id']),
    hospitalId: str(json['hospital_id']),
    hospital: str(json['hospital']),
    createdAt: date(json['created_at']),
  );
}

/// Résultat agrégé de `profile_get`.
class ProfileData {
  const ProfileData({
    required this.user,
    required this.subscriptions,
    required this.attestations,
    required this.children,
    this.donor,
    this.hospital,
  });

  final AppUser user;
  final List<Subscription> subscriptions;
  final List<Attestation> attestations;
  final List<Child> children;
  final DonorProfile? donor;
  final Hospital? hospital;

  factory ProfileData.fromJson(Map<String, dynamic> json) => ProfileData(
    user: AppUser.fromJson(asMap(json['user'])),
    subscriptions: asMapList(json['subscriptions'])
        .map(Subscription.fromJson)
        .toList(),
    attestations: asMapList(json['attestations'])
        .map(Attestation.fromJson)
        .toList(),
    children: asMapList(json['children']).map(Child.fromJson).toList(),
    donor: json['donor'] == null
        ? null
        : DonorProfile.fromJson(asMap(json['donor'])),
    hospital: json['hospital'] == null
        ? null
        : Hospital.fromJson(asMap(json['hospital'])),
  );
}

/// Proposition adressée par un client à un hôpital (docs/modifications-v2.md,
/// D2) : offre de don ou suggestion de collecte. Rien n'est planifié avant la
/// décision de l'hôpital.
class Proposal {
  const Proposal({
    required this.id,
    required this.clientId,
    required this.hospitalId,
    required this.kind,
    required this.status,
    this.clientName = '',
    this.clientPhone = '',
    this.hospital = '',
    this.bloodGroup = '',
    this.rh = '',
    this.preferredAt,
    this.slotHint = '',
    this.zone = '',
    this.participants = 0,
    this.message = '',
    this.decisionNote = '',
    this.decidedAt,
    this.appointmentId = '',
    this.campaignId = '',
    this.createdAt,
  });

  final String id;
  final String clientId;
  final String hospitalId;
  final String kind;
  final String status;
  final String clientName;
  final String clientPhone;
  final String hospital;
  final String bloodGroup;
  final String rh;
  final DateTime? preferredAt;
  final String slotHint;
  final String zone;
  final int participants;
  final String message;
  final String decisionNote;
  final DateTime? decidedAt;
  final String appointmentId;
  final String campaignId;
  final DateTime? createdAt;

  bool get isDonation => kind != 'campaign';
  bool get isPending => status == 'pending';
  String get group => '$bloodGroup$rh';

  factory Proposal.fromJson(Map<String, dynamic> json) => Proposal(
    id: str(json['id']),
    clientId: str(json['client_id']),
    hospitalId: str(json['hospital_id']),
    kind: str(json['kind']),
    status: str(json['status']),
    clientName: str(json['client_name']),
    clientPhone: str(json['client_phone']),
    hospital: str(json['hospital']),
    bloodGroup: str(json['blood_group']),
    rh: str(json['rh']),
    preferredAt: date(json['preferred_at']),
    slotHint: str(json['slot_hint']),
    zone: str(json['zone']),
    participants: integer(json['participants']),
    message: str(json['message']),
    decisionNote: str(json['decision_note']),
    decidedAt: date(json['decided_at']),
    appointmentId: str(json['appointment_id']),
    campaignId: str(json['campaign_id']),
    createdAt: date(json['created_at']),
  );
}

/// Résultat de `request_get`.
class RequestDetail {
  const RequestDetail({required this.request, required this.offers});

  final BloodRequest request;
  final List<OfferView> offers;

  factory RequestDetail.fromJson(Map<String, dynamic> json) => RequestDetail(
    request: BloodRequest.fromJson(asMap(json['request'])),
    offers: asMapList(json['offers']).map(OfferView.fromJson).toList(),
  );
}

/// Résultat de `results_get` / `analyses_unlock`.
class ResultsData {
  const ResultsData({
    required this.locked,
    required this.unlocked,
    required this.warning,
    required this.results,
  });

  final bool locked;
  final bool unlocked;
  final String warning;
  final List<TestResult> results;

  factory ResultsData.fromJson(Map<String, dynamic> json) => ResultsData(
    locked: boolean(json['locked']),
    unlocked: boolean(json['unlocked']),
    warning: str(json['warning']),
    results: asMapList(json['results']).map(TestResult.fromJson).toList(),
  );
}

/// Résultat de `vaccination_list`.
class VaccinationData {
  const VaccinationData({
    required this.vaccinations,
    required this.reminders,
    this.child,
  });

  final List<Vaccination> vaccinations;
  final List<Reminder> reminders;
  final Child? child;

  factory VaccinationData.fromJson(Map<String, dynamic> json) =>
      VaccinationData(
        vaccinations: asMapList(json['vaccinations'])
            .map(Vaccination.fromJson)
            .toList(),
        reminders: asMapList(json['reminders']).map(Reminder.fromJson).toList(),
        child: json['child'] == null
            ? null
            : Child.fromJson(asMap(json['child'])),
      );
}
