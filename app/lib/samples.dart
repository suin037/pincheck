// 링크가 없어도 바로 해 볼 수 있는 예시 영상 (결과를 미리 확인한 것)
const samples = [
  (label: '오사카 맛집 영상', sub: '유튜브 · 영상 속 가게를 한 번에 담아요.', url: 'https://www.youtube.com/watch?v=anHRFZBsijA'),
  (label: '오사카 맛집 10곳', sub: '인스타 릴스 · 가게 10곳을 한 번에 담아요.', url: 'https://www.instagram.com/reel/DZxFL22OBEz/'),
];

bool isSample(String url) => samples.any((s) => s.url == url.trim());
