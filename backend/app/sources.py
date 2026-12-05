import re
from dataclasses import dataclass, field
from urllib.parse import urlparse

import yt_dlp


@dataclass
class Segment:
    start: float
    text: str


@dataclass
class VideoText:
    url: str
    platform: str
    video_id: str = ""
    title: str = ""
    uploader: str = ""
    upload_date: str = ""
    description: str = ""
    segments: list[Segment] = field(default_factory=list)

    def as_prompt_text(self) -> str:
        lines = [f"플랫폼: {self.platform}", f"제목: {self.title}", f"작성자: {self.uploader}"]
        if self.description:
            lines += ["설명/캡션:", self.description]
        if self.segments:
            lines.append("자막:")
            for s in self.segments:
                sec = int(s.start)
                lines.append(f"[{sec // 60:02d}:{sec % 60:02d}] {s.text}")
        return "\n".join(lines)


def clean_url(url: str) -> str:
    # 공유 링크 뒤에 붙는 si=, igsh= 같은 값 제거 (watch?v= 는 남겨야 함)
    url = url.strip()
    p = urlparse(url)
    if "youtube.com" in p.netloc and p.path == "/watch":
        return url
    return url.split("?")[0]


def detect_platform(url: str) -> str:
    host = urlparse(url).netloc.lower()
    if "youtube.com" in host or "youtu.be" in host:
        return "youtube"
    if "instagram.com" in host:
        return "instagram"
    return "other"


def _ytdlp_info(url: str) -> dict:
    opts = {"quiet": True, "no_warnings": True, "skip_download": True}
    with yt_dlp.YoutubeDL(opts) as ydl:
        return ydl.extract_info(url, download=False)


def _youtube_transcript(video_id: str) -> list[Segment]:
    from youtube_transcript_api import YouTubeTranscriptApi

    fetched = YouTubeTranscriptApi().fetch(video_id, languages=["ko", "ja", "en"])
    return [Segment(start=s.start, text=s.text) for s in fetched]


YOUTUBE_ID = re.compile(r"(?:v=|youtu\.be/|shorts/)([\w-]{11})")


def fetch_video_text(url: str) -> VideoText:
    url = clean_url(url)
    platform = detect_platform(url)
    try:
        info = _ytdlp_info(url)
    except Exception:
        # 클라우드 서버에서는 YouTube가 요청을 막을 수 있어서, 유튜브는 영상 id만 뽑아 Gemini 영상 보기로 계속함
        m = YOUTUBE_ID.search(url)
        if platform != "youtube" or not m:
            raise
        info = {"id": m.group(1)}
    vt = VideoText(
        url=url,
        platform=platform,
        video_id=info.get("id", ""),
        title=info.get("title") or "",
        uploader=info.get("uploader") or info.get("channel") or "",
        upload_date=info.get("upload_date") or "",
        description=info.get("description") or "",
    )
    if platform == "youtube":
        try:
            vt.segments = _youtube_transcript(vt.video_id)
        except Exception:
            vt.segments = []
    return vt
