extends RefCounted
## Approximate east-side routing fitted to the 2003 county aerial.
## X points toward Turn 2 and negative Z away from the backstretch.

# Holes 11 and 12 along the speedway, then 5, 6 and 2 farther east.
const GREENS := [
	[Vector2(-148, -430), Vector2(15, 11), -18.0, 0.72],
	[Vector2(-611, -438), Vector2(16, 13), -15.0, 0.85],
	[Vector2(-492, -546), Vector2(17, 13), 14.0, 0.68],
	[Vector2(145, -494), Vector2(14, 12), -18.0, 0.76],
	[Vector2(-234, -626), Vector2(17, 13), 20.0, 0.72],
]
const TEES := [
	[Vector2(177, -420), Vector2(163, -430), 0.59],
	[Vector2(-184, -444), Vector2(-200, -446), 0.65],
	[Vector2(-280, -546), Vector2(-302, -544), 0.57],
	[Vector2(-144, -534), Vector2(-129, -530), 0.66],
	[Vector2(123, -600), Vector2(101, -606), 0.61],
]

const FAIRWAYS := [
	[
		Vector2(-23, -426), Vector2(-61, -422), Vector2(-95, -412), Vector2(-121, -414),
		Vector2(-134, -438), Vector2(-105, -456), Vector2(-61, -472), Vector2(-21, -486),
		Vector2(11, -486), Vector2(39, -470), Vector2(73, -458), Vector2(113, -448),
		Vector2(135, -437), Vector2(117, -432), Vector2(67, -442), Vector2(29, -445),
	],
	[
		Vector2(-218, -440), Vector2(-256, -450), Vector2(-292, -430), Vector2(-334, -432),
		Vector2(-374, -440), Vector2(-418, -428), Vector2(-460, -410), Vector2(-508, -412),
		Vector2(-549, -422), Vector2(-585, -420), Vector2(-609, -424), Vector2(-603, -444),
		Vector2(-555, -454), Vector2(-516, -464), Vector2(-482, -478), Vector2(-430, -488),
		Vector2(-392, -498), Vector2(-352, -500), Vector2(-312, -484), Vector2(-276, -474),
		Vector2(-240, -484), Vector2(-212, -478), Vector2(-204, -458),
	],
	[
		Vector2(-310, -528), Vector2(-340, -520), Vector2(-386, -522), Vector2(-428, -530),
		Vector2(-454, -530), Vector2(-496, -544), Vector2(-498, -554), Vector2(-474, -578),
		Vector2(-438, -582), Vector2(-394, -584), Vector2(-350, -578), Vector2(-318, -562),
		Vector2(-306, -542),
	],
	[
		Vector2(127, -488), Vector2(95, -492), Vector2(55, -510), Vector2(27, -512),
		Vector2(-5, -516), Vector2(-35, -518), Vector2(-73, -508), Vector2(-107, -508),
		Vector2(-115, -524), Vector2(-95, -546), Vector2(-55, -556), Vector2(-11, -564),
		Vector2(27, -550), Vector2(73, -538), Vector2(113, -514),
	],
	[
		Vector2(55, -616), Vector2(23, -596), Vector2(-19, -586), Vector2(-57, -578),
		Vector2(-85, -582), Vector2(-121, -572), Vector2(-172, -576), Vector2(-208, -588),
		Vector2(-234, -610), Vector2(-226, -636), Vector2(-198, -640), Vector2(-162, -626),
		Vector2(-127, -616), Vector2(-83, -624), Vector2(-49, -622), Vector2(-23, -630),
		Vector2(21, -648), Vector2(49, -638),
	],
]
const PONDS := [
	[
		Vector2(73, -388), Vector2(59, -398), Vector2(49, -411), Vector2(51, -425),
		Vector2(63, -432), Vector2(95, -428), Vector2(133, -416), Vector2(161, -404),
		Vector2(171, -390), Vector2(159, -383), Vector2(131, -381),
	],
]
const BUNKERS := [
	[
		Vector2(-152, -446), Vector2(-168, -450), Vector2(-164, -458), Vector2(-150, -462),
		Vector2(-134, -456), Vector2(-131, -451), Vector2(-140, -449),
	],
	[
		Vector2(-512, -420), Vector2(-506, -426), Vector2(-484, -424), Vector2(-478, -418),
		Vector2(-486, -414),
	],
	[
		Vector2(-577, -416), Vector2(-583, -422), Vector2(-577, -424), Vector2(-559, -422),
		Vector2(-557, -416),
	],
	[
		Vector2(-440, -512), Vector2(-446, -522), Vector2(-438, -530), Vector2(-416, -526),
		Vector2(-390, -526), Vector2(-362, -530), Vector2(-340, -524), Vector2(-348, -518),
		Vector2(-376, -514), Vector2(-410, -512),
	],
	[
		Vector2(-166, -544), Vector2(-170, -550), Vector2(-164, -556), Vector2(-150, -556),
		Vector2(-138, -548), Vector2(-142, -544),
	],
	[
		Vector2(-1, -556), Vector2(3, -562), Vector2(23, -564), Vector2(41, -556),
		Vector2(47, -548), Vector2(37, -548),
	],
	[
		Vector2(155, -492), Vector2(149, -504), Vector2(157, -510), Vector2(169, -502),
		Vector2(181, -496), Vector2(183, -492), Vector2(173, -488),
	],
	[
		Vector2(-13, -574), Vector2(-15, -582), Vector2(-9, -588), Vector2(7, -590),
		Vector2(11, -582), Vector2(-3, -580),
	],
	[
		Vector2(-168, -610), Vector2(-172, -614), Vector2(-170, -620), Vector2(-158, -618),
		Vector2(-152, -610), Vector2(-158, -606),
	],
	[
		Vector2(45, -628), Vector2(43, -642), Vector2(53, -642), Vector2(61, -636),
		Vector2(61, -630),
	],
]
const CART_PATHS := [
	[
		Vector2(187, -375), Vector2(201, -382), Vector2(199, -404), Vector2(183, -418),
		Vector2(157, -444), Vector2(129, -460), Vector2(83, -474), Vector2(51, -486),
		Vector2(17, -500), Vector2(-11, -504), Vector2(-57, -494), Vector2(-83, -482),
		Vector2(-113, -476), Vector2(-144, -476), Vector2(-174, -472), Vector2(-198, -486),
		Vector2(-202, -500), Vector2(-230, -506), Vector2(-262, -496), Vector2(-290, -496),
		Vector2(-314, -506), Vector2(-342, -508), Vector2(-376, -496), Vector2(-404, -494),
		Vector2(-444, -486), Vector2(-472, -474), Vector2(-508, -470), Vector2(-543, -460),
		Vector2(-577, -452), Vector2(-605, -454), Vector2(-631, -462),
	],
	[
		Vector2(199, -404), Vector2(215, -460), Vector2(207, -496), Vector2(211, -524),
		Vector2(231, -546), Vector2(263, -554), Vector2(286, -588), Vector2(326, -614),
	],
	[
		Vector2(-202, -500), Vector2(-194, -534), Vector2(-206, -556), Vector2(-236, -570),
		Vector2(-268, -566), Vector2(-290, -542), Vector2(-282, -506), Vector2(-262, -496),
	],
	[
		Vector2(211, -524), Vector2(193, -546), Vector2(185, -570), Vector2(173, -594),
		Vector2(149, -604), Vector2(105, -592), Vector2(65, -578), Vector2(37, -568),
		Vector2(17, -558),
	],
	[
		Vector2(-162, -464), Vector2(-180, -436), Vector2(-176, -414), Vector2(-196, -400),
		Vector2(-224, -414), Vector2(-252, -440),
	],
]
const CREEK := [
	Vector2(-925, -737), Vector2(-820, -670), Vector2(-730, -592), Vector2(-672, -575),
	Vector2(-594, -567), Vector2(-545, -581),
	Vector2(-496, -584), Vector2(-472, -594), Vector2(-444, -616), Vector2(-428, -648),
	Vector2(-396, -670), Vector2(-350, -680), Vector2(-312, -676), Vector2(-276, -680),
	Vector2(-244, -694), Vector2(-206, -702), Vector2(-166, -694), Vector2(-109, -698),
	Vector2(-63, -700), Vector2(-5, -712), Vector2(43, -718), Vector2(103, -710),
	Vector2(155, -698), Vector2(203, -672), Vector2(241, -660), Vector2(278, -646),
	Vector2(332, -640), Vector2(384, -618), Vector2(426, -614), Vector2(500, -607),
	Vector2(585, -631), Vector2(660, -675), Vector2(750, -736), Vector2(880, -802),
	Vector2(1000, -851),
]
const TREES := [
	Vector2(27, -426), Vector2(181, -381), Vector2(201, -450), Vector2(179, -470),
	Vector2(137, -467), Vector2(105, -472), Vector2(25, -488), Vector2(-23, -490),
	Vector2(-77, -490), Vector2(-158, -494), Vector2(-170, -510), Vector2(-152, -522),
	Vector2(-148, -562), Vector2(-115, -564), Vector2(-79, -572), Vector2(133, -554),
	Vector2(121, -522), Vector2(161, -564), Vector2(145, -576), Vector2(91, -578),
	Vector2(159, -622), Vector2(123, -648), Vector2(67, -674), Vector2(19, -670),
	Vector2(-23, -652), Vector2(-89, -646), Vector2(-111, -628), Vector2(-166, -656),
	Vector2(-210, -658), Vector2(-264, -644), Vector2(-308, -628), Vector2(-344, -604),
	Vector2(-382, -592), Vector2(-432, -604), Vector2(-516, -570), Vector2(-569, -549),
	Vector2(-535, -504), Vector2(-488, -494), Vector2(-458, -510), Vector2(-296, -514),
	Vector2(-286, -417), Vector2(-262, -420), Vector2(-232, -432), Vector2(-326, -416),
	Vector2(-410, -410), Vector2(-450, -400),
]
