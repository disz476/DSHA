extends Node
## 《诡秘之主》全卷主线剧情导演：按原著八卷关键节点推进。
## 每章是可进入的调查/护送/战斗/仪式事件；主线角色以“你的同行者/被卷入者”方式参与，
## 不强迫你取代克莱恩或提前发放高序列能力。原著角色与组织使用本地官方设定集。

signal chapter_changed

const CHAPTERS := [
	{"id":"c01_01","volume":1,"vol_name":"小丑","title":"安提哥努斯笔记","place":"tingen","min_seq":10,"kind":"investigate",
	 "intro":"你在廷根醒来，手里多了一本不属于自己的旧笔记。安提哥努斯家族的墨迹像活物，教会正在寻找它。先走遍旧宅的三处异常痕迹，别直视那些突然出现的字。",
	 "clues":["被撕去的日记残页","逆转的占卜阵","不属于活人的脚印"],"clue_text":["纸上的名字被反复刮去，只剩下‘安提哥努斯’。它似乎在诱使你读下去。","灵性残留指向城西的旧宅，笔记可能把某种东西引到了这里。","泥地上的鞋印从房间中央走向墙里，墙却没有任何门。"],
	 "enemy":"mad_beyonder","enemy_count":2,"reward":160,"after":"你从笔记的夹缝里找到值夜者的联络暗号。有人邀请你加入值夜者。"},
	{"id":"c01_02","volume":1,"vol_name":"小丑","title":"值夜者的门槛","place":"tingen","min_seq":9,"kind":"investigate",
	 "intro":"邓恩·史密斯没有问你从哪里来，只问你还记不记得自己是谁。成为非凡者之前，先学会在教会里做一名普通人：检查封印物、辨认失控征兆、与队友并肩。",
	 "clues":["值夜者的武器库","封印物登记册","老尼尔的炼金台"],"clue_text":["银弹和净化弹分门别类，选择正确的弹药比逞强更重要。","每一件封印物都有编号、能力与代价；只凭外观判断它的人通常活不久。","老尼尔提醒你：魔药的关键不是掌握，是消化；不是挖掘，是扮演。"],
	 "enemy":"cultist","enemy_count":2,"reward":240,"after":"你获得了正式值夜者的临时徽章，也被允许接触廷根的隐秘档案。"},
	{"id":"c01_03","volume":1,"vol_name":"小丑","title":"苜蓿号与雪伦夫人","place":"tingen","min_seq":8,"kind":"battle",
	 "intro":"廷根的河面浮起不该有的白雾。苜蓿号上的人不是简单的溺水，雪伦夫人的影子在死者之间来回穿梭。带上银弹，去码头查明这条线索。",
	 "clues":["湿漉漉的船票","被撕碎的合影","暗红色的香粉"],"clue_text":["船票上的日期早于乘客的死亡时间。","合影里每个人的脸都被剪掉，只有雪伦夫人笑得温柔。","香粉里混着灵性粉末，能诱导人做同一个梦。"],
	 "enemy":"sharon_lady","enemy_count":1,"reward":420,"after":"雪伦夫人的秘密被揭开一角，真正的阴谋却仍在廷根的钟楼下。"},
	{"id":"c01_04","volume":1,"vol_name":"小丑","title":"兰尔乌斯的献祭","place":"tingen","min_seq":7,"kind":"boss",
	 "intro":"值夜者查到了兰尔乌斯的踪迹：他用失踪者的心脏布置仪式，想借邪神的力量改变廷根。今晚你必须穿过地下通道，阻止祭坛完成。",
	 "clues":["地下通道的烛痕","写满献祭名单的纸","祭坛旁的空棺"],"clue_text":["蜡烛不是照明，而是在为某个存在指路。","名单上最后一个人名被墨水覆盖，纸背仍有你的姓氏。","空棺里铺着新鲜的黑布，像有人早已替谁准备好了结局。"],
	 "enemy":"cult_officiant","enemy_count":1,"reward":760,"after":"祭坛被摧毁，兰尔乌斯的死并没有结束一切；更大的阴影开始注视你。"},
	{"id":"c01_05","volume":1,"vol_name":"小丑","title":"因斯·赞格威尔","place":"tingen","min_seq":6,"kind":"boss",
	 "intro":"因斯·赞格威尔带着 0-08 的力量现身。阿勒苏霍德之笔让每一件事都像是早已写好的巧合。不要追着文字的安排走，找到你仍能做决定的那一刻。",
	 "clues":["被改写的行动记录","断裂的银色笔尖","最后一页空白"],"clue_text":["每一次‘巧合’都把值夜者引向同一个位置。","笔尖残留的灵性指向因斯曾经停留的房间。","空白页比任何文字都危险——下一句话可能由你来写。"],
	 "enemy":"ins_zangwill","enemy_count":1,"reward":1300,"after":"你撕下了那一页剧本。廷根守住了，代价却被灰雾牢牢记下。"},

	{"id":"c02_01","volume":2,"vol_name":"无面人","title":"夏洛克·莫里亚蒂","place":"backlund_east","min_seq":8,"kind":"investigate",
	 "intro":"你来到贝克兰德，化名与否已经不重要。明斯克街的私家侦探需要挣钱，也需要学会把非凡藏在日常里。第一单委托来自一个抱着旧帽子的男孩。",
	 "clues":["伊恩的旧帽子","雇主留下的车票","巷尾的左轮弹壳"],"clue_text":["男孩说他的雇主昨晚被几个黑衣人带走，赏金只有几张皱巴巴的纸币。","车票指向一条通往东区的路，背后的字迹被水浸过。","弹壳上有黑帮的标志，说明这不是普通的失踪案。"],
	 "enemy":"thug","enemy_count":3,"reward":460,"after":"你接下侦探的身份，第一次发现赚钱、保密和救人并不总能同时做到。"},
	{"id":"c02_02","volume":2,"vol_name":"无面人","title":"大使的阴谋","place":"backlund_east","min_seq":7,"kind":"battle",
	 "intro":"伊恩雇主之死牵出因蒂斯驻鲁恩大使贝克朗·马丹。猎人与阴谋家在谈判桌后移动棋子，黑帮只是伸到街上的一只手。",
	 "clues":["被烧掉的外交信","大使馆的印章","码头军火清单"],"clue_text":["信里没有名字，只有一个关于‘疾病’的隐喻。","印章的蜡还没有冷，刚有人从这里离开。","清单上的枪械数量足以让几条街陷入混乱。"],
	 "enemy":"cult_zealot","enemy_count":4,"reward":780,"after":"大使的线索指向极光会与 A 先生。贝克兰德的雨开始带着铁锈味。"},
	{"id":"c02_03","volume":2,"vol_name":"无面人","title":"大雾霾前夜","place":"backlund_east","min_seq":6,"kind":"escort",
	 "intro":"一种看不见的疾病在东区蔓延。普通人以为是雾和煤烟，只有你知道那是某种仪式的前奏。护送药剂和报案人穿过三条街，别让任何无辜者倒下。",
	 "clues":["空药瓶上的日期","死者家属的口述","倒五芒星标记"],"clue_text":["药瓶的生产日期比病症出现晚了两周，说明有人提前准备了‘解药’。","几名病重者都去过同一座教堂附近的下水道。","标记被人故意画在孩子们够不到的高度。"],
	 "enemy":"mad_beyonder","enemy_count":4,"reward":1080,"after":"你把药剂送到医院，却发现雾霾真正覆盖的并不只是贝克兰德的肺。"},
	{"id":"c02_04","volume":2,"vol_name":"无面人","title":"真实造物主降临","place":"backlund_east","min_seq":5,"kind":"boss",
	 "intro":"极光会的仪式终于撕开天幕。A 先生站在献祭中央，真实造物主的影子压过街区。你不能让这座城市成为神降的容器。",
	 "clues":["A 先生的祭袍","被扭曲的祈祷词","天空中的血色缝隙"],"clue_text":["祭袍内衬缝着救赎蔷薇的旧纹章。","祈祷词每读一遍，周围的影子就离活人更近一步。","缝隙之后不是天空，而是一张正在倾听的脸。"],
	 "enemy":"faceless_bishop","enemy_count":1,"reward":1900,"after":"神降被暂时阻止。你明白了一个名字的意义：无面人不是没有脸，而是可以替任何人活一次。"},

	{"id":"c03_01","volume":3,"vol_name":"旅行家","title":"格尔曼·斯帕罗","place":"bayam_port","min_seq":6,"kind":"investigate",
	 "intro":"海上的赏金比陆地更直接，也更危险。你以格尔曼·斯帕罗的身份登船，寻找晋升秘偶大师需要的美人鱼，顺便接下几份不太干净的海盗委托。",
	 "clues":["苏尼亚海图","美人鱼的传闻","海盗船的暗号"],"clue_text":["海图上有一处被人特意抹去的航线。","渔民说月圆时能听见歌声，听见的人不一定回得来。","暗号属于齐林格斯的旧部，赏金猎人也会成为别人的赏金。"],
	 "enemy":"sequence5_hunter","enemy_count":2,"reward":980,"after":"你拿到第一份真正可靠的海图，下一站是传闻中的美人鱼海域。"},
	{"id":"c03_02","volume":3,"vol_name":"旅行家","title":"海盗将军的赏金","place":"bayam_port","min_seq":5,"kind":"battle",
	 "intro":"齐林格斯的旧部在港口交换封印物。你需要在双方交易完成前截下货物，最好连那位海盗将军的脑袋一起带走。",
	 "clues":["黑市交易的铜牌","蠕动的饥饿的传闻","海神信徒的鳞片"],"clue_text":["铜牌背面刻着交易时间与一艘没有登记的船名。","有人说那副手套已经换了主人，但它的胃口从来没有变。","鳞片上沾着不属于人类的灵性，海神的信徒正在附近。"],
	 "enemy":"blood_earl","enemy_count":1,"reward":1680,"after":"海上赏金到账，但你离秘偶大师的晋升仪式还差最关键的一步。"},
	{"id":"c03_03","volume":3,"vol_name":"旅行家","title":"美人鱼的最后歌声","place":"bayam_port","min_seq":4,"kind":"ritual",
	 "intro":"秘偶大师的晋升需要一场真正的仪式。美人鱼的歌声在潮水里形成最后一道门，守住自己的心神，别让歌声替你选择。",
	 "clues":["潮水中的银色鳞片","被歌声困住的水手","月下的珊瑚祭台"],"clue_text":["鳞片里的歌声并不邪恶，它只是让你听见最想要的东西。","水手反复说着同一句话，仿佛灵魂已经离开了身体。","祭台上的纹路和秘偶大师的晋升仪式完全吻合。"],
	 "enemy":"deep_high_priest","enemy_count":1,"reward":2400,"after":"你在歌声中保住了自我，丝线终于开始听从你的指尖。"},
	{"id":"c03_04","volume":3,"vol_name":"旅行家","title":"回到贝克兰德","place":"backlund_east","min_seq":4,"kind":"boss",
	 "intro":"旅行结束，旧仇未了。你以新的身份回到贝克兰德，在复仇和继续向前之间，必须亲手做出选择。",
	 "clues":["旧宅的灰","没有寄出的信","无面人的镜子"],"clue_text":["灰里还留着熟悉的气味，廷根从未真正离开。","信纸上的名字一个个被划掉，最后只剩下活着的人。","镜中的脸终于不再由别人决定。"],
	 "enemy":"ins_zangwill","enemy_count":1,"reward":2800,"after":"复仇不是终点。你开始寻找更高序列的真相与下一段旅程。"},

	{"id":"c04_01","volume":4,"vol_name":"不死者","title":"道恩·唐泰斯的日常","place":"backlund_west","min_seq":4,"kind":"investigate",
	 "intro":"你以道恩·唐泰斯的身份进入贝克兰德的上流社交圈。房产、慈善、股票和晚宴都是伪装，真正要查的是藏在礼貌背后的异常。",
	 "clues":["慈善晚宴的请柬","乔治三世的画像","贵族管家的账册"],"clue_text":["请柬上的纹章来自一个不该出现在此处的家族。","画像的眼睛在任何角度都像是在看你。","账册里有几笔没有用途的巨额支出。"],
	 "enemy":"secret_keeper","enemy_count":3,"reward":1800,"after":"贵族生活没有让你忘记自己是谁，反而让你看见更大的棋盘。"},
	{"id":"c04_02","volume":4,"vol_name":"不死者","title":"黑皇帝陵寝","place":"loen","min_seq":3,"kind":"battle",
	 "intro":"黑皇帝的陵寝并不欢迎活人。秩序在这里被扭曲成另一种秩序，守卫重复着几千年前的命令。找到通往最深处的门。",
	 "clues":["陵寝入口的碑文","被污染的王冠","没有名字的石棺"],"clue_text":["碑文上的法律每读一遍就会改变一个字。","王冠让周围的人短暂忘记自己是谁。","石棺里躺着的人可能比你更像活人。"],
	 "enemy":"ruin_warden","enemy_count":2,"reward":2600,"after":"你带出了陵寝的秘密，却听见某个古老存在在叫你的真名。"},
	{"id":"c04_03","volume":4,"vol_name":"不死者","title":"命运的捉弄","place":"loen","min_seq":3,"kind":"boss",
	 "intro":"偷盗者途径的天使开始追逐你。阿蒙的分身总在你最熟悉的角落出现，偷走的不只是物品，还有时间、身份和选择。",
	 "clues":["停在同一秒的怀表","被替换的影子","单片眼镜的反光"],"clue_text":["怀表的指针明明没有动，你却已经老去了一天。","影子的动作比你慢半拍，像有人正在学习成为你。","镜片里映出的不是你，而是另一个戴着礼帽的人。"],
	 "enemy":"divine_child","enemy_count":1,"reward":3200,"after":"你摆脱了这一次追逐，但阿蒙已经记住了你的气息。"},

	{"id":"c05_01","volume":5,"vol_name":"红祭司","title":"战争的引线","place":"trier","min_seq":3,"kind":"escort",
	 "intro":"因蒂斯的工厂连夜生产武器，列车的车厢里藏着军人的名单。战争不再只是报纸上的词。护送线人和证据离开特里尔，别让最后一份证据落到敌人手里。",
	 "clues":["军工厂的夜班表","被加密的铁路运单","血色祷告书"],"clue_text":["夜班表显示工厂每天都在超负荷运转。","运单上的目的地连起来是一张战争地图。","祷告书把战争称作‘献给红祭司的盛宴’。"],
	 "enemy":"storm_zealot","enemy_count":4,"reward":2300,"after":"线人活了下来，战争的真相却被更多国家的旗帜盖住。"},
	{"id":"c05_02","volume":5,"vol_name":"红祭司","title":"乔治三世的成神仪式","place":"backlund_west","min_seq":2,"kind":"boss",
	 "intro":"乔治三世要借战争和民众的锚点踏上黑皇帝的神位。仪式一旦完成，整个鲁恩都会被改写。你必须在他的神国成形之前击碎王座。",
	 "clues":["王宫地下的祭坛","被征集的民众祷告","空悬的黑皇帝王冠"],"clue_text":["祭坛的纹路与黑皇帝陵寝同源。","无数人的祷告被强行导向同一个名字。","王冠没有主人，却在等待一个愿意戴上它的人。"],
	 "enemy":"river_cardinal","enemy_count":1,"reward":3900,"after":"王座碎裂，神位没有落在乔治三世头上；可战争仍会继续。"},
	{"id":"c05_03","volume":5,"vol_name":"红祭司","title":"愚者的塔罗会","place":"backlund_west","min_seq":2,"kind":"ritual",
	 "intro":"灰雾之上，塔罗会的成员交换情报、配方和材料。你也终于能把自己的经历放上牌桌：一场真正的交易不该只靠金币衡量。",
	 "clues":["世界的情报纸牌","倒吊人的海域图","正义的委托信"],"clue_text":["纸牌上记录的不是命运，而是一次次被改变的选择。","海域图标出了神弃之地的边缘。","委托信里藏着奥黛丽对战争真相的担忧。"],
	 "enemy":"faceless_bishop","enemy_count":1,"reward":3400,"after":"塔罗会不再只是旁观者，你们开始在历史里主动落子。"},

	{"id":"c06_01","volume":6,"vol_name":"逐光者","title":"神弃之地的光","place":"forsaken","min_seq":2,"kind":"battle",
	 "intro":"神弃之地没有正常的白天。这里的怪物以记忆和信仰为食，救援队的火把只能照亮眼前几步。找到失踪的探索者，把他们带回光里。",
	 "clues":["探索队的火炬","刻在石壁上的求援","黑暗中的人工太阳"],"clue_text":["火炬里的火焰没有温度，却能驱散最浓的阴影。","石壁上的字来自几十年前的队伍，求救声却一直延续到今天。","那轮太阳不是太阳，却能让死者暂时忘记自己已经死了。"],
	 "enemy":"dark_wraith","enemy_count":5,"reward":3000,"after":"你带回了几个人，也带回了神弃之地不肯熄灭的求救声。"},
	{"id":"c06_02","volume":6,"vol_name":"逐光者","title":"亚当的剧本","place":"forsaken","min_seq":1,"kind":"boss",
	 "intro":"亚当站在所有故事的背面。他不需要命令你，只需要让你相信每一步都是自己的选择。找到剧本的空白处，夺回你的下一行。",
	 "clues":["救赎蔷薇的旧纹章","作家的空白书页","空想中的另一座城市"],"clue_text":["纹章证明亚当从未真正离开过历史。","空白书页正在自动书写你的动作，试着做出完全相反的决定。","城市里的每个人都知道你的名字，但没有人真的见过你。"],
	 "enemy":"divine_child","enemy_count":1,"reward":4800,"after":"你没有战胜空想家，却成功让故事偏离了他的安排。"},

	{"id":"c07_01","volume":7,"vol_name":"倒吊人","title":"白银城的归来","place":"forsaken","min_seq":1,"kind":"escort",
	 "intro":"白银城的人们终于看见外面的世界，却不知道阳光也会成为新的考验。护送他们穿过最后一道黑暗，别让任何人停在门后。",
	 "clues":["白银城的火种","巨人的遗骨","新生的麦穗"],"clue_text":["火种不是为了照亮，而是为了记住来路。","巨人的遗骨指向一扇早已倒塌的门。","麦穗在黑暗中发芽，说明土地终于愿意接受新的生命。"],
	 "enemy":"grey_fog_spawn","enemy_count":5,"reward":3600,"after":"白银城的人看见了太阳，你也终于明白‘守护’不是把他们永远藏起来。"},
	{"id":"c07_02","volume":7,"vol_name":"倒吊人","title":"阿蒙的终局","place":"loen","min_seq":0,"kind":"boss",
	 "intro":"阿蒙站在时间的尽头。祂可以偷走你的序列、你的过去，甚至你想反抗祂的念头。现在，轮到你把属于未来的一切拿回来。",
	 "clues":["无数个相同的人","被偷走的一分钟","最后一张空白牌"],"clue_text":["每个阿蒙都声称自己是本体，别被这个答案骗住。","那一分钟里只有你记得发生过什么。","空白牌没有名字，正适合写下一个新的结局。"],
	 "enemy":"divine_child","enemy_count":1,"reward":6200,"after":"阿蒙的笑声消失在灰雾里。你仍站在那里，仍知道自己是谁。"},

	{"id":"c08_01","volume":8,"vol_name":"愚者","title":"源堡与天尊","place":"loen","min_seq":0,"kind":"ritual",
	 "intro":"源堡的门终于打开。九大源质的旧日气息、天尊的意志和你一路积累的锚点同时涌来。不要只看力量，记住是谁把你送到这里。",
	 "clues":["源堡的青铜长桌","最初的光门","属于你的锚点"],"clue_text":["长桌上的每一张椅子都对应一段仍未结束的历史。","光门之后没有答案，只有一个愿意替你回答的存在。","有人记得你的名字、你的善举和你的犹豫，这比神性更能让你保持清醒。"],
	 "enemy":"spirit_king","enemy_count":1,"reward":7600,"after":"你暂时稳住了天尊的侵蚀。接下来要做的不是成为别人，而是保住自己。"},
	{"id":"c08_02","volume":8,"vol_name":"愚者","title":"灰雾之上的沉睡","place":"loen","min_seq":0,"kind":"final",
	 "intro":"末日临近，外神注视着这个世界。你已经成为能回应祈祷的存在，却也不得不接受沉睡与等待。最后的仪式是把自己的名字交给未来。",
	 "clues":["塔罗会的最后召集","七神的神国投影","灰雾中的第一缕晨光"],"clue_text":["每一张牌都代表一个仍在继续前进的人。","神明的道路不同，却在末日面前指向同一个方向。","晨光落在灰雾上，像有人仍在等你醒来。"],
	 "enemy":"spirit_king","enemy_count":1,"reward":12000,"after":"全卷主线完成。世界没有结束，你的传说仍可继续。"},
]

var active: Dictionary = {}
var clue_objects: Array = []
var battle_enemies: Array = []
var escort_npcs: Array = []
var _waypoint_cd := 0.0


func _ready() -> void:
	pass


func current_index() -> int:
	return clampi(int(GameState.flags.get("canon_chapter_index", 0)), 0, CHAPTERS.size())


func completed_count() -> int:
	return int(GameState.flags.get("canon_chapter_completed", 0))


func current_chapter() -> Dictionary:
	var idx := current_index()
	if idx >= CHAPTERS.size():
		return {}
	return CHAPTERS[idx]


func available_chapters() -> Array:
	var out: Array = []
	for c in CHAPTERS:
		if int(c.get("volume", 1)) <= 1 or int(c.get("min_seq", 10)) >= GameState.sequence or MetaProgress.cheat_active():
			out.append(c)
	return out


func can_start(c: Dictionary) -> Dictionary:
	if c.is_empty():
		return {"ok":false,"message":"全卷主线已经完成。"}
	if not active.is_empty():
		return {"ok":false,"message":"当前还有一章正在执行，请先完成或放弃。"}
	if int(c.get("min_seq", 10)) < GameState.sequence and not MetaProgress.cheat_active():
		return {"ok":false,"message":"这章需要至少序列 %d（当前序列 %d）。先把魔药消化好，别提前触碰高序列。" % [int(c["min_seq"]), GameState.sequence]}
	return {"ok":true}


func start_chapter(cid: String, world) -> Dictionary:
	if not active.is_empty():
		return {"ok":false,"message":"请先完成当前章节。"}
	var chosen: Dictionary = {}
	for c in CHAPTERS:
		if str(c["id"]) == cid:
			chosen = c.duplicate(true)
			break
	if chosen.is_empty():
		return {"ok":false,"message":"找不到这一章。"}
	var chk := can_start(chosen)
	if not bool(chk.get("ok", false)):
		return chk
	# 固定城市只放线索和 NPC；战斗章节会引导出城进入独立剧情战场。
	var st := {
		"id":cid,"title":str(chosen["title"]),"volume":int(chosen["volume"]),"vol_name":str(chosen["vol_name"]),
		"kind":str(chosen["kind"]),"place":str(chosen["place"]),"stage":"briefing","clues":0,"clue_total":int(chosen.get("clues", []).size()),
		"clue_notes":[],"battle_killed":0,"battle_total":int(chosen.get("enemy_count", 1)),"reward":int(chosen["reward"]),
		"enemy":str(chosen["enemy"]),"intro":str(chosen["intro"]),"after":str(chosen["after"]),
		"clue_labels":chosen.get("clues", []),"clue_texts":chosen.get("clue_text", []),
		"spawned_battle":false,"chapter_started":WorldClock.day_index(),
	}
	GameState.flags["canon_chapter_active"] = st
	active = st
	chapter_changed.emit()
	_begin(world)
	return {"ok":true,"message":"第 %d 卷《%s》· %s 已开启。%s" % [int(chosen["volume"]), str(chosen["vol_name"]), str(chosen["title"]), str(chosen["intro"])]}


func resume(world) -> void:
	active = GameState.flags.get("canon_chapter_active", {}).duplicate(true)
	if active.is_empty():
		return
	if str(active.get("stage", "")) == "briefing":
		_begin(world)
	elif str(active.get("stage", "")) == "battle" and world.mode == "overworld":
		_spawn_battle(world)


func _begin(world) -> void:
	if world == null or active.is_empty():
		return
	# 不强制瞬移：先给引路点；在对应城市进入后放置可调查物件。
	if str(active.get("stage", "")) == "briefing":
		if world.mode == "fixed" and _place_matches(world):
			_place_clues(world)
		else:
			var gate = _nearest_exit(world)
			if gate != Vector2.INF and world.has_method("set_waypoint"):
				world.set_waypoint(gate, "前往剧情区域")
			world.notify("本章需要前往对应城市/区域。按地图上的城门、车站和交通建筑前往；进入后剧情物件会出现。", "quest")


func _place_matches(world) -> bool:
	var p := str(active.get("place", ""))
	if p == "loen":
		return world.mode == "overworld"
	return p in [str(world.map_id), str(world.region_id), str(GameState.active_zone)] or str(world.map_id).find(p) >= 0


func _nearest_exit(world) -> Vector2:
	var best := Vector2.INF
	var d := INF
	for o in world.objects:
		if is_instance_valid(o) and str(o.data.get("action", "")) == "exit":
			var nd: float = o.position.distance_to(world.player.position)
			if nd < d:
				d = nd
				best = o.position
	return best


func _place_clues(world) -> void:
	_clear_clues(world)
	var labels: Array = active.get("clue_labels", [])
	for i in range(labels.size()):
		var angle := -PI * 0.5 + float(i) * 2.1
		var pos: Vector2 = world.player.position + Vector2(cos(angle), sin(angle)) * (130.0 + float(i) * 62.0)
		if world.has_method("_free_spot_near"):
			pos = world._free_spot_near(pos)
		var o = world._add_object("poi", "canon_clue_%s_%d" % [str(active["id"]), i], "剧情线索·" + str(labels[i]), pos, {"action":"canon_clue","poi":{"index":i,"chapter":str(active["id"])}})
		o.set_meta("canon_clue_index", i)
		clue_objects.append(o)
	active["stage"] = "investigate" if labels.size() > 0 else "battle"
	GameState.flags["canon_chapter_active"] = active
	if labels.size() > 0:
		world.set_waypoint((clue_objects[0] as Node2D).position, "剧情线索（走近按交互）")
	else:
		_enter_battle_guidance(world)


func _clear_clues(world) -> void:
	for o in world.objects.duplicate():
		if is_instance_valid(o) and str(o.data.get("action", "")) == "canon_clue":
			world.objects.erase(o)
			o.queue_free()
	clue_objects.clear()


func collect_clue(obj, world) -> Dictionary:
	if active.is_empty() or str(active.get("stage", "")) != "investigate":
		return {"ok":false,"message":"当前不在剧情调查阶段。"}
	var idx := int(obj.data.get("poi", {}).get("index", 0))
	var texts: Array = active.get("clue_texts", [])
	var notes: Array = active.get("clue_notes", [])
	if idx in notes:
		return {"ok":false,"message":"这条线索已经记录过了。"}
	notes.append(idx)
	active["clue_notes"] = notes
	active["clues"] = notes.size()
	var txt := str(texts[idx]) if idx < texts.size() else "一条重要线索。"
	GameState.flags["canon_chapter_active"] = active
	if is_instance_valid(obj):
		world.objects.erase(obj)
		obj.queue_free()
	Progression.register_acting("detect", 2.0)
	world.notify("剧情取证 %d/%d：%s" % [int(active["clues"]), int(active["clue_total"]), txt], "quest")
	if int(active["clues"]) >= int(active["clue_total"]):
		active["stage"] = "battle"
		GameState.flags["canon_chapter_active"] = active
		world.notify("线索已经串起来了。接下来是本章的关键行动：%s。" % _battle_instruction(), "legend")
		_enter_battle_guidance(world)
	else:
		for o in world.objects:
			if is_instance_valid(o) and str(o.data.get("action", "")) == "canon_clue":
				world.set_waypoint(o.position, "下一处剧情线索")
				break
	chapter_changed.emit()
	return {"ok":true,"text":txt,"done":int(active["clues"]) >= int(active["clue_total"])}


func _battle_instruction() -> String:
	match str(active.get("kind", "battle")):
		"escort": return "出城进入荒野，护送剧情 NPC 穿过伏击区"
		"ritual": return "出城进入仪式场景，守住祭坛并抵抗幻境"
		"boss", "final": return "出城进入关键战场，击败本章的敌人"
	return "前往城外荒野，处理本章的异常"


func _enter_battle_guidance(world) -> void:
	if world == null:
		return
	if world.mode == "overworld":
		_spawn_battle(world)
	else:
		var gate := _nearest_exit(world)
		if gate != Vector2.INF:
			world.set_waypoint(gate, "城门（剧情战场）")


func _spawn_battle(world) -> void:
	if active.is_empty() or bool(active.get("spawned_battle", false)) or world.mode != "overworld":
		return
	var count := int(active.get("battle_total", 1))
	var enemy_id := str(active.get("enemy", "thug"))
	if GameData.enemy(enemy_id).is_empty():
		enemy_id = "mad_beyonder"
	var anchor: Vector2 = world._free_spot_near(world.player.position + Vector2(240.0, -70.0)) if world.has_method("_free_spot_near") else world.player.position + Vector2(240.0, -70.0)
	battle_enemies.clear()
	for i in range(count):
		var tid := enemy_id
		if str(active.get("kind", "")) not in ["boss","final"] and i > 0 and count > 2:
			tid = "cultist" if i % 2 == 0 else "mad_beyonder"
		var scale := 1.0
		if str(active.get("kind", "")) in ["boss","final"]:
			scale = 1.0 + float(int(active.get("volume", 1))) * 0.08
		var e = world._spawn_enemy(tid, anchor + Vector2((i % 3) * 55.0, int(i / 3) * 55.0), scale, true)
		if e != null:
			e.set_meta("canon_chapter_enemy", str(active["id"]))
			if "display_name" in e:
				e.display_name = "剧情·" + str(e.display_name)
			battle_enemies.append(e)
	active["spawned_battle"] = true
	GameState.flags["canon_chapter_active"] = active
	world.set_waypoint(anchor, "剧情战场：" + str(active["title"]))
	world.notify("剧情战场已展开：%s。本章不会在城市安全区内刷怪。" % str(active["title"]), "combat")
	if str(active.get("kind", "")) in ["escort", "ritual"]:
		_spawn_support_object(world, anchor)


func _spawn_support_object(world, anchor: Vector2) -> void:
	var kind := str(active.get("kind", ""))
	var o = world._add_object("poi", "canon_ritual_site", "剧情仪式祭坛" if kind == "ritual" else "剧情护送终点", anchor + Vector2(0, 95), {"action":"canon_support","poi":{"chapter":str(active["id"])}})
	o.set_meta("canon_support", true)
	world.set_waypoint(o.position, "完成剧情目标")


func support_interact(world) -> Dictionary:
	if active.is_empty():
		return {"ok":false}
	var kind := str(active.get("kind", ""))
	if kind == "ritual":
		if int(active.get("battle_killed", 0)) < int(active.get("battle_total", 1)):
			return {"ok":false,"message":"先清除祭坛周围的干扰者。"}
		active["ritual_done"] = true
		active["stage"] = "complete"
		GameState.flags["canon_chapter_active"] = active
		world.enter_action("ritual", {"canon_chapter":str(active["id"])})
		return {"ok":true,"message":"仪式场景已开启：站在祭坛中心，抵挡三波幻境。"}
	elif kind == "escort":
		active["escort_done"] = true
		active["stage"] = "complete"
		GameState.flags["canon_chapter_active"] = active
		world.notify("你护送剧情 NPC 穿过了伏击区，最后一名线人也活着抵达。", "good")
		finish_chapter(world)
		return {"ok":true}
	return {"ok":false}


func on_action_finished(success: bool, data: Dictionary, world) -> void:
	if active.is_empty() or not success:
		return
	var kind := str(data.get("kind", ""))
	if kind in ["ritual", "ascend"] and str(active.get("kind", "")) in ["ritual", "final"]:
		active["ritual_done"] = true
		active["stage"] = "complete"
		GameState.flags["canon_chapter_active"] = active
		finish_chapter(world)


func _on_enemy_died(e) -> void:
	on_enemy_killed(e)


func on_enemy_killed(e) -> void:
	if active.is_empty() or e == null or not e.has_meta("canon_chapter_enemy"):
		return
	if str(e.get_meta("canon_chapter_enemy")) != str(active.get("id", "")):
		return
	active["battle_killed"] = int(active.get("battle_killed", 0)) + 1
	GameState.flags["canon_chapter_active"] = active
	var left := int(active.get("battle_total", 1)) - int(active["battle_killed"])
	var scene = Engine.get_main_loop().current_scene
	var world = scene.world if scene != null and "world" in scene else null
	if world != null:
		world.notify("剧情战斗：%s，剩余 %d 个目标。" % [str(active["title"]), maxi(0, left)], "combat")
		if left <= 0 and str(active.get("kind", "")) not in ["escort", "ritual"]:
			finish_chapter(world)


func tick_world(world, delta: float) -> void:
	_waypoint_cd -= delta
	if active.is_empty() or world == null:
		return
	if str(active.get("stage", "")) == "battle" and world.mode == "overworld" and not bool(active.get("spawned_battle", false)):
		_spawn_battle(world)
	if str(active.get("kind", "")) == "ritual" and bool(active.get("ritual_done", false)):
		return


func finish_chapter(world) -> void:
	if active.is_empty():
		return
	var title := str(active.get("title", ""))
	var vol := int(active.get("volume", 1))
	var reward := int(active.get("reward", 100))
	var after := str(active.get("after", ""))
	GameState.money += reward
	GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + reward
	GameState.flags["canon_chapter_completed"] = completed_count() + 1
	GameState.flags["canon_chapter_index"] = maxi(current_index(), CHAPTERS.find(_find_chapter(str(active["id"]))) + 1)
	GameState.flags.erase("canon_chapter_active")
	# 主线奖励按卷提供配方/材料线索，不直接送高阶能力
	if vol >= 2:
		GameState.add_item("artifact_fragment", 1 if vol < 5 else 2)
	if vol >= 4:
		GameState.add_item("mat_divinity_shard", 1)
	var recipes: Array = GameData.recipes.keys()
	for rid in recipes:
		var r: Dictionary = GameData.recipes[rid]
		if str(r.get("pathway", "")) == GameState.pathway_id and int(r.get("seq", 9)) == maxi(1, GameState.sequence - 1):
			GameState.learn_recipe(str(rid))
			break
	QuestSystem.on_action("canon_chapter_complete")
	active = {}
	_clear_clues(world)
	chapter_changed.emit()
	if world != null:
		world.notify("全卷主线完成：第 %d 卷《%s》· %s\n%s\n主线报酬 +%d 便士（%s）" % [vol, _vol_name(vol), title, after, reward, EconomicLife.fmt(reward)], "legend")
		world.float_text(world.player.position + Vector2(0, -44), "主线完成 +%d 便士" % reward, Color(1.0, 0.84, 0.35), 20)
	Sfx.play("levelup", 1.0)


func _find_chapter(cid: String) -> Dictionary:
	for c in CHAPTERS:
		if str(c["id"]) == cid:
			return c
	return {}


func _vol_name(v: int) -> String:
	for c in CHAPTERS:
		if int(c["volume"]) == v:
			return str(c["vol_name"])
	return "灰雾"


func abandon(world) -> void:
	active = {}
	GameState.flags.erase("canon_chapter_active")
	if world != null:
		_clear_clues(world)
	chapter_changed.emit()


func chapter_status_text() -> String:
	if active.is_empty():
		return "暂无进行中的全卷主线章节"
	var stage := str(active.get("stage", ""))
	if stage == "investigate":
		return "调查 %d/%d · 跟随金色光轨走近线索按交互" % [int(active.get("clues", 0)), int(active.get("clue_total", 0))]
	if stage == "battle":
		return "关键战斗 %d/%d · 出城前往剧情战场" % [int(active.get("battle_killed", 0)), int(active.get("battle_total", 1))]
	return stage


func all_volumes() -> Array:
	return ["小丑", "无面人", "旅行家", "不死者", "红祭司", "逐光者", "倒吊人", "愚者"]


func chapter_destination() -> String:
	if active.is_empty():
		return ""
	var place := str(active.get("place", "tingen"))
	return place


func go_to_chapter(world) -> Dictionary:
	if active.is_empty():
		return {"ok":false,"message":"先开启一个全卷主线章节。"}
	var dest := chapter_destination()
	if dest == "loen" or dest == "forsaken":
		if world.mode == "overworld":
			resume(world)
			return {"ok":true,"message":"已抵达剧情荒野，跟随金色光轨前进。"}
		_enter_battle_guidance(world)
		return {"ok":true,"message":"先出城进入荒野，剧情光轨会继续引导。"}
	if str(world.map_id) == dest:
		resume(world)
		return {"ok":true,"message":"已进入本章城市，跟随金色光轨寻找剧情线索。"}
	if TransitSystem.is_public_destination(dest):
		var r: Dictionary = TransitSystem.start_journey(world, dest)
		if bool(r.get("ok", false)):
			return {"ok":true,"message":"已购买前往本章城市的公共交通票。车厢到站后剧情物件会出现。"}
		return {"ok":false,"message":"本章目的地为 %s，当前没有直达公共班次；请打开旅行面板到车站中转。%s" % [str(GameData.fixed_maps.get(dest, {}).get("name", dest)), str(r.get("message", ""))]}
	return {"ok":false,"message":"请从城门出城后前往本章区域。"}
