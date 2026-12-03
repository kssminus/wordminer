class_name DefenseStageCatalog
extends RefCounted
## Themes reference existing bundle IDs and never introduce or silently unlock new words.

const STAGES := [
	{"name": "첫 인사", "sample": "xin chào · cảm ơn · xin lỗi", "words": ["xin-chao", "cam-on", "xin-loi", "toi", "ban"]},
	{"name": "먹고 마시기", "sample": "ăn · uống · nước", "words": ["an", "uong", "nuoc", "co", "khong", "muon"]},
	{"name": "이름과 가족", "sample": "tên · gia đình · mẹ · bố", "words": ["ten", "gia-dinh", "me", "bo", "ban", "toi"]},
	{"name": "숫자와 수량", "sample": "một · hai · bao nhiêu", "words": ["mot", "hai", "bao-nhieu", "co", "khong", "nuoc"]},
	{"name": "여기와 저기", "sample": "đây · đó · kia", "words": ["day", "do", "kia", "la", "co", "ten"]},
	{"name": "만남과 작별", "sample": "xin chào · khỏe · tạm biệt", "words": ["xin-chao", "khoe", "tam-biet", "cam-on", "xin-loi", "ban"]},
	{"name": "성조로 구분하기", "sample": "nước · bạn · bố · rất", "words": ["nuoc", "ban", "bo", "rat", "me", "la", "uong", "co"]},
	{"name": "원하는 것 말하기", "sample": "muốn · có · không", "words": ["muon", "co", "khong", "an", "uong", "nuoc", "bao-nhieu"]},
	{"name": "우리와 일상 대화", "sample": "chúng tôi · tôi · bạn", "words": ["chung-toi", "toi", "ban", "khoe", "rat", "la", "gia-dinh"]},
	{"name": "종합 복습", "sample": "지금까지 배운 표현 전체", "words": []},
]


static func get_stage(stage: int) -> Dictionary:
	return STAGES[clampi(stage, 1, STAGES.size()) - 1]
