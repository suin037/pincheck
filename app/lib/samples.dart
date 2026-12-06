// 링크가 없어도 바로 해 볼 수 있는 예시 영상 (결과를 미리 확인한 것)
const samples = [
  (label: '기타큐슈 1박 2일 쇼츠', sub: '화면 자막 속 가게 이름까지', url: 'https://www.youtube.com/shorts/3aC9jRjOZSk'),
  (label: '오사카 맛집 10곳 릴스', sub: '인스타 설명란에서 찾기', url: 'https://www.instagram.com/reel/DZxFL22OBEz/'),
];

bool isSample(String url) => samples.any((s) => s.url == url.trim());
