extends RefCounted
## Static game data: weapons, skills, enemies, shop and missions.

const SKILL_ORDER := ["vit", "aim", "end", "log", "arm"]
const SKILLS := {
	"vit": {"name": "Vitalitas", "desc": "+20 HP maksimum per tingkat.", "max": 5},
	"aim": {"name": "Penembak Jitu", "desc": "+8% damage dan peluru lebih presisi.", "max": 5},
	"end": {"name": "Ketahanan", "desc": "+20% stamina dan lari lebih cepat.", "max": 5},
	"log": {"name": "Logistik", "desc": "Isi ulang lebih cepat, +20% kapasitas amunisi.", "max": 5},
	"arm": {"name": "Baja", "desc": "-6% damage diterima, +1 kapasitas granat.", "max": 5},
}

const WEAPON_ORDER := ["pistol", "rifle", "shotgun", "sniper", "launcher"]
const WEAPONS := {
	"pistol": {
		"name": "P-9 Pistol", "dmg": 26.0, "rpm": 380.0, "auto": false, "mag": 12, "ammo": "9mm",
		"spread": 1.6, "ads_spread": 0.45, "recoil": 1.3, "range": 90.0, "reload": 1.4, "pellets": 1,
		"sound": "pistol_shot", "price": 0, "zoom": 1.2, "upgrade_price": 250,
		"desc": "Pistol semi-otomatis yang andal. Amunisi hemat."},
	"rifle": {
		"name": "AR-7 Senapan Serbu", "dmg": 30.0, "rpm": 620.0, "auto": true, "mag": 30, "ammo": "556",
		"spread": 2.4, "ads_spread": 0.5, "recoil": 1.0, "range": 220.0, "reload": 2.1, "pellets": 1,
		"sound": "rifle_shot", "price": 0, "zoom": 1.4, "upgrade_price": 400,
		"desc": "Senapan serbu otomatis. Seimbang untuk segala jarak."},
	"shotgun": {
		"name": "SG-12 Shotgun", "dmg": 15.0, "rpm": 75.0, "auto": false, "mag": 6, "ammo": "12g",
		"spread": 5.0, "ads_spread": 3.6, "recoil": 3.2, "range": 45.0, "reload": 2.6, "pellets": 9,
		"sound": "shotgun_shot", "price": 900, "zoom": 1.2, "upgrade_price": 450,
		"desc": "Mematikan di jarak dekat. Cocok untuk menyerbu bangunan."},
	"sniper": {
		"name": "DMR-50 Runduk", "dmg": 130.0, "rpm": 48.0, "auto": false, "mag": 5, "ammo": "762",
		"spread": 3.5, "ads_spread": 0.02, "recoil": 4.0, "range": 650.0, "reload": 2.8, "pellets": 1,
		"sound": "sniper_shot", "price": 1800, "zoom": 5.0, "scope": true, "upgrade_price": 700,
		"desc": "Senapan runduk dengan teropong 5x. Satu tembakan kepala, satu musuh."},
	"launcher": {
		"name": "RL-4 Peluncur Roket", "dmg": 300.0, "rpm": 30.0, "auto": false, "mag": 1, "ammo": "rocket",
		"spread": 1.5, "ads_spread": 0.4, "recoil": 5.0, "range": 350.0, "reload": 3.2, "pellets": 1,
		"sound": "rocket_launch", "price": 3000, "zoom": 1.6, "explosive": true, "radius": 7.0,
		"upgrade_price": 900, "desc": "Roket anti-tank. Satu-satunya jawaban untuk lapis baja."},
}

const AMMO := {
	"9mm": {"name": "Amunisi 9mm", "max": 120, "pack": 36, "price": 60},
	"556": {"name": "Amunisi 5.56mm", "max": 240, "pack": 60, "price": 110},
	"12g": {"name": "Peluru Shotgun", "max": 48, "pack": 12, "price": 90},
	"762": {"name": "Amunisi 7.62mm", "max": 40, "pack": 10, "price": 120},
	"rocket": {"name": "Roket RL-4", "max": 6, "pack": 2, "price": 350},
}

const ITEMS := {
	"medkit": {"name": "Kotak P3K", "price": 150, "desc": "Memulihkan 60 HP. Tekan Q untuk memakai."},
	"grenade": {"name": "Granat Fragmentasi", "price": 120, "desc": "Lempar dengan G. Meledak setelah 2,5 detik."},
	"armor": {"name": "Pelat Rompi", "price": 220, "desc": "Memulihkan pelindung tubuh hingga 100."},
}

const ENEMIES := {
	"rifleman": {"name": "Prajurit Legiun", "hp": 100.0, "weapon": "e_rifle", "xp": 25, "money": [10, 35], "speed": 4.4},
	"heavy": {"name": "Penembak Berat", "hp": 200.0, "weapon": "e_lmg", "xp": 45, "money": [25, 60], "speed": 3.3},
	"sniper": {"name": "Penembak Runduk", "hp": 80.0, "weapon": "e_sniper", "xp": 45, "money": [20, 50], "speed": 4.0},
	"officer": {"name": "Perwira Legiun", "hp": 140.0, "weapon": "e_smg", "xp": 60, "money": [40, 90], "speed": 4.6},
	"colonel": {"name": "Kolonel Draven", "hp": 1100.0, "weapon": "e_lmg", "xp": 500, "money": [400, 400], "speed": 3.6},
	"ally": {"name": "Prajurit Garuda", "hp": 160.0, "weapon": "a_rifle", "xp": 0, "money": [0, 0], "speed": 5.0},
}

const NPC_WEAPONS := {
	"e_rifle": {"dmg": 7.0, "rpm": 420.0, "burst": [3, 6], "range": 95.0, "sound": "rifle_shot2", "spread": 2.0, "model": "rifle"},
	"e_lmg": {"dmg": 6.0, "rpm": 640.0, "burst": [6, 12], "range": 85.0, "sound": "mg_shot", "spread": 3.0, "model": "lmg"},
	"e_sniper": {"dmg": 34.0, "rpm": 30.0, "burst": [1, 1], "range": 230.0, "sound": "sniper_shot", "spread": 0.45, "model": "sniper"},
	"e_smg": {"dmg": 6.0, "rpm": 720.0, "burst": [4, 9], "range": 55.0, "sound": "smg_shot", "spread": 2.8, "model": "smg"},
	"a_rifle": {"dmg": 16.0, "rpm": 450.0, "burst": [3, 6], "range": 100.0, "sound": "rifle_shot", "spread": 1.8, "model": "rifle"},
}

## Main story missions and side missions.
const QUESTS := [
	{
		"id": "m1", "main": true, "giver": "hendra", "title": "Operasi Fajar", "zone": "village",
		"brief": "Prajurit, selamat datang di Lembah Sentosa. Legiun Besi menduduki Desa Karang di sebelah timur laut posko ini. Warga sudah mengungsi, jadi tidak ada lagi yang perlu ditahan. Rebut desa itu dan bersihkan dari pasukan musuh.",
		"active": "Desa Karang ada di timur laut. Ikuti jalan tanah dari gerbang posko. Hati-hati dengan penembak di dalam rumah.",
		"done": "Kerja bagus! Desa Karang kembali di tangan kita. Bendera Garuda berkibar lagi di sana.",
		"objectives": [{"type": "zone", "zone": "village", "text": "Rebut Desa Karang"}],
		"xp": 250, "money": 400, "unlock": "m2",
	},
	{
		"id": "m2", "main": true, "giver": "hendra", "title": "Mata dan Telinga", "zone": "radio",
		"brief": "Legiun mengatur pasukannya lewat menara radio di Bukit Elang, lurus ke utara dari posko ini. Selama menara itu berdiri, mereka bisa memanggil bala bantuan kapan saja. Pasang bahan peledak di kaki menara, lalu menjauh.",
		"active": "Menara radio ada di puncak Bukit Elang, di sudut barat laut lembah, lurus ke utara dari posko. Waspadai penembak runduk di sana.",
		"done": "Menara runtuh, komunikasi mereka lumpuh! Sekarang mereka buta dan tuli.",
		"objectives": [{"type": "flag", "key": "radio_destroyed", "text": "Hancurkan menara radio di Bukit Elang"}],
		"xp": 350, "money": 650, "unlock": "m3",
	},
	{
		"id": "m3", "main": true, "giver": "hendra", "title": "Api di Gudang", "zone": "depot",
		"brief": "Intel kita menemukan Depot Timur di seberang sungai. Di sanalah Legiun menimbun amunisi untuk serangan besar. Hancurkan tiga tumpukan amunisi mereka. Tembak tong bahan bakar di dekatnya kalau perlu, ledakannya akan membantu.",
		"active": "Depot Timur ada di seberang sungai, ikuti jalan ke timur dan seberangi jembatan. Tumpukan amunisi bisa dihancurkan dengan granat, roket, atau tembakan beruntun.",
		"done": "Lihat asap itu! Serangan besar mereka batal. Tinggal satu sasaran lagi.",
		"objectives": [{"type": "count", "key": "caches", "target": 3, "text": "Hancurkan tumpukan amunisi"}],
		"xp": 450, "money": 900, "unlock": "m4",
	},
	{
		"id": "m4", "main": true, "giver": "hendra", "title": "Kepala Ular", "zone": "hq",
		"brief": "Inilah saatnya. Benteng Besi di timur laut adalah markas besar Legiun, dan di sanalah Kolonel Draven bersembunyi bersama tank beratnya, si Raksasa. Peluru biasa tidak akan menembus lapis baja tank itu. Bawa roket atau granat. Hancurkan tanknya, lumpuhkan Draven, dan perang ini selesai.",
		"active": "Benteng Besi ada di timur laut, di seberang jembatan utara. Peluncur roket bisa dibeli di Kopral Dewi.",
		"done": "Draven tumbang dan Raksasa jadi besi tua! Lembah Sentosa bebas. Kau pahlawan Garuda, prajurit.",
		"objectives": [
			{"type": "flag", "key": "tank_destroyed", "text": "Hancurkan tank Raksasa"},
			{"type": "flag", "key": "colonel_dead", "text": "Lumpuhkan Kolonel Draven"},
		],
		"xp": 900, "money": 1500, "unlock": "",
	},
	{
		"id": "s1", "main": false, "giver": "sari", "title": "Dokumen Rahasia", "zone": "",
		"brief": "Perwira Legiun selalu membawa dokumen rencana operasi, dan beberapa berkas tertinggal di pos-pos mereka. Kumpulkan lima dokumen intel untukku. Setiap lembar bisa menyelamatkan nyawa.",
		"active": "Dokumen intel berupa map merah di atas meja. Ada satu di setiap pos musuh: Desa Karang, Pos Simpang, Bukit Elang, Depot Timur, dan Benteng Besi.",
		"done": "Luar biasa. Dengan ini kita tahu setiap langkah mereka. Ini imbalanmu.",
		"objectives": [{"type": "count", "key": "intel", "target": 5, "text": "Kumpulkan dokumen intel"}],
		"xp": 250, "money": 700, "unlock": "",
	},
	{
		"id": "s2", "main": false, "giver": "bayu", "title": "Pemburu", "zone": "",
		"brief": "Hah, anak baru? Buktikan kau bukan cuma pajangan. Lumpuhkan tiga puluh tentara Legiun, lalu kembali ke sini. Aku punya hadiah untuk prajurit yang serius.",
		"active": "Tiga puluh, nak. Aku menghitung.",
		"done": "Tiga puluh! Kau memang serius. Ambil ini, dan teruslah hidup.",
		"objectives": [{"type": "count", "key": "kills", "target": 30, "relative": true, "text": "Lumpuhkan tentara Legiun"}],
		"xp": 350, "money": 600, "unlock": "",
	},
]

const NPCS := {
	"hendra": {"name": "Mayor Hendra", "role": "Komandan Posko", "kind": "quest"},
	"sari": {"name": "Letnan Sari", "role": "Perwira Intelijen", "kind": "quest"},
	"bayu": {"name": "Sersan Bayu", "role": "Veteran", "kind": "quest"},
	"dewi": {"name": "Kopral Dewi", "role": "Logistik", "kind": "shop"},
	"rahmat": {"name": "Dokter Rahmat", "role": "Tim Medis", "kind": "medic"},
}

## Conversation topics and greetings for the base staff.
const TALK := {
	"hendra": {
		"greet": [
			"Prajurit. Situasi di lembah ini genting, jadi dengarkan baik-baik.",
			"Laporan, prajurit? Setiap jam yang kita buang, Legiun makin kuat.",
			"Kau masih berdiri. Bagus. Lembah ini butuh orang sepertimu.",
		],
		"topics": [
			["Apa yang terjadi di lembah ini?", "Tiga bulan lalu Legiun Besi menyeberangi perbatasan dan menduduki Lembah Sentosa. Warga sudah kami ungsikan ke selatan. Posko Garuda ini satu-satunya pijakan kita yang tersisa, dan dari sinilah kita merebut kembali semuanya."],
			["Siapa Kolonel Draven?", "Komandan Legiun di lembah ini. Cerdik, kejam, dan tak pernah jauh dari tank kesayangannya, si Raksasa. Selama dia hidup, pasukannya akan terus bertahan. Jangan hadapi dia tanpa persiapan."],
			["Ada saran untuk bertempur?", "Jangan berdiri di tempat terbuka. Jongkok di balik penutup, tembak dengan membidik, lalu pindah. Regumu akan mengikutimu, gunakan mereka. Dan kalau terluka, kembali ke posko. Dokter Rahmat selalu siap."],
		],
	},
	"sari": {
		"greet": [
			"Intel adalah senjata, prajurit. Kadang lebih tajam dari peluru.",
			"Ada kabar dari garis depan?",
		],
		"topics": [
			["Apa yang kau ketahui tentang Legiun?", "Mereka disiplin tapi kaku. Pasukannya bekerja berkelompok dan saling memanggil bantuan lewat radio. Hancurkan menara radio mereka dan setiap pos akan terisolasi."],
			["Bagaimana cara menyelinap?", "Penglihatan mereka lebih buruk kalau kau berjongkok, dan mereka butuh waktu untuk yakin dengan apa yang dilihat. Tembakan tanpa sasaran jelas akan memancing seluruh pos. Pilih momenmu."],
		],
	},
	"bayu": {
		"greet": [
			"Heh. Masih hidup, anak baru?",
			"Kopiku dingin, perang belum selesai. Ada apa?",
		],
		"topics": [
			["Sudah berapa lama kau bertugas?", "Dua puluh tahun, nak. Dulu lembah ini tempatku memancing. Sekarang aku menghitung peluru, bukan ikan. Suatu hari nanti, kita kembalikan semuanya seperti dulu."],
			["Senjata apa yang bagus?", "Senapan serbumu cukup untuk segala hal. Shotgun untuk masuk rumah, senapan runduk untuk bukit. Tapi untuk tank? Cuma roket yang bicara. Tabung uangmu, belilah dari Dewi."],
		],
	},
	"dewi": {
		"greet": [
			"Butuh apa? Peluru, granat, atau mainan baru?",
			"Gudang masih penuh. Asal kreditmu juga penuh.",
		],
		"topics": [
			["Dari mana kau dapat semua barang ini?", "Konvoi dari selatan, tiap minggu. Kadang kurang, kadang lebih. Peluncur roket itu titipan khusus dari markas besar, jadi jangan sampai hilang, ya."],
		],
	},
	"rahmat": {
		"greet": [
			"Duduk dulu. Biar kulihat lukamu.",
			"Lagi-lagi kau. Setidaknya kali ini kau datang sendiri, bukan ditandu.",
		],
		"topics": [
			["Tips bertahan hidup, dok?", "Kotak P3K bisa kau pakai kapan saja dengan tombol Q. Di luar posko tubuhmu cuma bisa pulih sedikit. Di sini, di dekat tenda medis, kau akan pulih sepenuhnya."],
		],
	},
}

const VICTORY_TEXT := "Dengan tumbangnya Kolonel Draven dan hancurnya Raksasa, sisa pasukan Legiun Besi mundur melewati perbatasan. Warga Lembah Sentosa mulai pulang ke rumah mereka. Bendera Garuda berkibar di setiap bukit.\n\nPerang ini dimenangkan oleh keberanianmu, prajurit."

const TIPS := [
	"Jongkok (C) membuatmu lebih sulit dilihat dan tembakanmu lebih stabil.",
	"Tahan klik kanan untuk membidik. Tembakan kepala memberi damage 2,4 kali lipat.",
	"Musuh di dekat menara radio bisa memanggil bala bantuan. Hancurkan menaranya!",
	"Tong bahan bakar merah meledak jika ditembak. Gunakan untuk keuntunganmu.",
	"Kembali ke Posko Garuda untuk memulihkan nyawa dan pelindung tubuh.",
	"Peluru biasa tidak mempan pada tank. Gunakan roket atau granat.",
	"Naik level memberi Poin Keahlian. Buka layar Karakter dengan Tab.",
	"Rekan seregumu akan mengikutimu dan ikut bertempur. Mereka kembali jika gugur.",
	"Kumpulkan amunisi, uang, dan P3K dari musuh yang tumbang.",
]

## Keyboard wording in the texts above and how it reads with the on-screen
## touch controls (see for_input).
const TOUCH_WORDING := [
	["Jongkok (C) membuatmu", "Jongkok membuatmu"],
	["Tahan klik kanan untuk membidik.", "Ketuk tombol bidik (lingkaran berkas silang) untuk membidik."],
	["Buka layar Karakter dengan Tab.", "Buka layar Karakter lewat tombol di kiri atas."],
	["Tekan Q untuk memakai.", "Ketuk tombol hati di sebelah panel senjata untuk memakai."],
	["kapan saja dengan tombol Q.", "kapan saja lewat tombol hati di layar."],
]


static func for_input(text: String, touch: bool) -> String:
	## Swap keyboard hints for touch-screen ones when playing on a phone.
	if not touch:
		return text
	for pair in TOUCH_WORDING:
		text = text.replace(String(pair[0]), String(pair[1]))
	return text


const ZONE_NAMES := {
	"base": "Posko Garuda", "village": "Desa Karang", "checkpoint": "Pos Simpang", "radio": "Bukit Elang",
	"depot": "Depot Timur", "hq": "Benteng Besi",
}


static func quest(id: String) -> Dictionary:
	for q in QUESTS:
		if q["id"] == id:
			return q
	return {}
