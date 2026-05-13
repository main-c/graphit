import 'media_info.dart';

/// Représente un job de téléchargement retourné par l'API.
class Job {
  const Job({
    required this.jobId,
    required this.status,
    required this.url,
    required this.createdAt,
    this.progress,
    this.speed,
    this.eta,
    this.filePath,
    this.errorMessage,
    this.platform,
    this.title,
    this.thumbnail,
  });

  final String jobId;
  final JobStatus status;
  final String url;
  final String createdAt;
  final double? progress; // 0–100
  final String? speed; // ex: "2.3 MB/s"
  final int? eta; // secondes
  final String? filePath;
  final String? errorMessage;
  final String? platform;
  final String? title;
  final String? thumbnail;

  bool get isDone => status == JobStatus.done;
  bool get isError => status == JobStatus.error;
  bool get isActive =>
      status == JobStatus.downloading || status == JobStatus.processing;

  factory Job.fromJson(Map<String, dynamic> json) => Job(
        jobId: json['job_id'] as String,
        status: JobStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => JobStatus.pending,
        ),
        url: json['url'] as String,
        createdAt: json['created_at'] as String,
        progress: (json['progress'] as num?)?.toDouble(),
        speed: json['speed'] as String?,
        eta: json['eta'] as int?,
        filePath: json['file_path'] as String?,
        errorMessage: json['error_message'] as String?,
        platform: json['platform'] as String?,
        title: json['title'] as String?,
        thumbnail: json['thumbnail'] as String?,
      );

  Job copyWith({
    JobStatus? status,
    double? progress,
    String? speed,
    int? eta,
    String? filePath,
    String? errorMessage,
    String? title,
    String? thumbnail,
  }) =>
      Job(
        jobId: jobId,
        status: status ?? this.status,
        url: url,
        createdAt: createdAt,
        progress: progress ?? this.progress,
        speed: speed ?? this.speed,
        eta: eta ?? this.eta,
        filePath: filePath ?? this.filePath,
        errorMessage: errorMessage ?? this.errorMessage,
        platform: platform,
        title: title ?? this.title,
        thumbnail: thumbnail ?? this.thumbnail,
      );
}

/// Batch de téléchargements (playlist)
class Batch {
  const Batch({
    required this.batchId,
    required this.total,
    required this.completed,
    required this.failed,
    required this.inProgress,
    required this.pending,
    required this.progressPercent,
    required this.jobIds,
    required this.jobs,
  });

  final String batchId;
  final int total;
  final int completed;
  final int failed;
  final int inProgress;
  final int pending;
  final double progressPercent;
  final List<String> jobIds;
  final List<Job> jobs;

  factory Batch.fromJson(Map<String, dynamic> json) => Batch(
        batchId: json['batch_id'] as String,
        total: json['total'] as int,
        completed: json['completed'] as int,
        failed: json['failed'] as int,
        inProgress: json['in_progress'] as int,
        pending: json['pending'] as int,
        progressPercent: (json['progress_percent'] as num).toDouble(),
        jobIds: List<String>.from(json['job_ids'] as List),
        jobs: (json['jobs'] as List<dynamic>)
            .map((j) => Job.fromJson(j as Map<String, dynamic>))
            .toList(),
      );
}
