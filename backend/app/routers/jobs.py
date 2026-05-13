"""
Router /api/v1/jobs

Endpoints :
  GET /jobs/{job_id}          → état d'un téléchargement individuel
  GET /jobs/batch/{batch_id}  → progression globale d'un lot
"""


import os

from typing import Optional, List

from fastapi import APIRouter, HTTPException, Query
from fastapi.responses import FileResponse

from app.schemas.media import BatchStatusResponse, JobStatus, JobStatusResponse
from app.services.downloader import get_batch, get_job

router = APIRouter(prefix="/jobs", tags=["Jobs"])


@router.get(
    "",
    response_model=List[JobStatusResponse],
    summary="Liste des jobs",
    description="Retourne tous les jobs, filtrés optionnellement par device_id.",
)
async def list_jobs(
    device_id: Optional[str] = Query(None, description="Filtrer par device"),
) -> List[JobStatusResponse]:
    from app.services.downloader import jobs as _jobs
    result = []
    for job in _jobs.values():
        if device_id and job.get("device_id") != device_id:
            continue
        result.append(JobStatusResponse(
            job_id=job["job_id"],
            status=job["status"],
            progress=job.get("progress"),
            speed=job.get("speed"),
            eta=job.get("eta"),
            file_path=job.get("file_path"),
            error_message=job.get("error_message"),
            created_at=job["created_at"],
            url=job["url"],
            platform=job.get("platform"),
            title=job.get("title"),
            thumbnail=job.get("thumbnail"),
            device_id=job.get("device_id"),
        ))
    # Tri par date décroissante
    result.sort(key=lambda j: j.created_at, reverse=True)
    return result


@router.get(
    "/{job_id}",
    response_model=JobStatusResponse,
    summary="État d'un job",
    description="Retourne la progression, la vitesse, l'ETA et le chemin du fichier final.",
)
async def get_job_status(job_id: str) -> JobStatusResponse:
    job = get_job(job_id)
    if job is None:
        raise HTTPException(
            status_code=404,
            detail=f"Job '{job_id}' introuvable. Il a peut-être expiré.",
        )

    return JobStatusResponse(
        job_id=job["job_id"],
        status=job["status"],
        progress=job.get("progress"),
        speed=job.get("speed"),
        eta=job.get("eta"),
        file_path=job.get("file_path"),
        error_message=job.get("error_message"),
        created_at=job["created_at"],
        url=job["url"],
        platform=job.get("platform"),
        title=job.get("title"),
    )


@router.get(
    "/{job_id}/file",
    summary="Télécharger le fichier d'un job terminé",
    description="Sert le fichier produit par un job DONE. Utilisé par le client mobile pour rapatrier le média.",
)
async def download_job_file(job_id: str) -> FileResponse:
    job = get_job(job_id)
    if job is None:
        raise HTTPException(
            status_code=404,
            detail=f"Job '{job_id}' introuvable.",
        )
    if job["status"] != JobStatus.DONE:
        raise HTTPException(
            status_code=400,
            detail="Le téléchargement n'est pas encore terminé.",
        )
    file_path: str | None = job.get("file_path")
    if not file_path or not os.path.exists(file_path):
        raise HTTPException(
            status_code=404,
            detail="Fichier introuvable sur le serveur (peut-être expiré).",
        )
    return FileResponse(
        path=file_path,
        filename=os.path.basename(file_path),
        media_type="application/octet-stream",
    )


@router.get(
    "/batch/{batch_id}",
    response_model=BatchStatusResponse,
    summary="Progression d'un batch",
    description="Retourne le nombre de vidéos terminées, en cours et en erreur.",
)
async def get_batch_status(batch_id: str) -> BatchStatusResponse:
    batch = get_batch(batch_id)
    if batch is None:
        raise HTTPException(
            status_code=404,
            detail=f"Batch '{batch_id}' introuvable. Il a peut-être expiré.",
        )

    job_ids: list[str] = batch["job_ids"]
    job_responses: list[JobStatusResponse] = []
    completed = failed = in_progress = pending = 0

    for jid in job_ids:
        job = get_job(jid)
        if not job:
            continue

        status: JobStatus = job["status"]
        match status:
            case JobStatus.DONE:
                completed += 1
            case JobStatus.ERROR:
                failed += 1
            case JobStatus.DOWNLOADING | JobStatus.PROCESSING:
                in_progress += 1
            case _:
                pending += 1

        job_responses.append(
            JobStatusResponse(
                job_id=job["job_id"],
                status=status,
                progress=job.get("progress"),
                speed=job.get("speed"),
                eta=job.get("eta"),
                file_path=job.get("file_path"),
                error_message=job.get("error_message"),
                created_at=job["created_at"],
                url=job["url"],
                platform=job.get("platform"),
                title=job.get("title"),
            )
        )

    total = len(job_ids)
    progress_pct = round(completed / total * 100, 1) if total else 0.0

    return BatchStatusResponse(
        batch_id=batch_id,
        total=total,
        completed=completed,
        failed=failed,
        in_progress=in_progress,
        pending=pending,
        progress_percent=progress_pct,
        job_ids=job_ids,
        jobs=job_responses,
    )
