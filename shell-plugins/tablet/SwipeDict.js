.pragma library

// Bilingual English (US QWERTY) + Persian (ISIRI 9147 فارسی) SHARK2-style
// swipe-typing dictionary & multi-channel path-matching engine (<2ms in QML JS).
//
// Coordinates match Tablet.qml's exact RowLayout key centers:
//   EN Row 0 (10 keys, 0..10): centers 0.5 .. 9.5
//   EN Row 1 (18px inset + 9 keys + 18px inset): centers 0.80 .. 9.20 (step 1.05)
//   EN Row 2 (Shift 1.4 + 7 keys + BS 1.4 = 9.8 across 0..10): centers 1.94 .. 8.06 (step 1.02)

var KEY_POS_EN = {
  q:[0.50,0], w:[1.50,0], e:[2.50,0], r:[3.50,0], t:[4.50,0], y:[5.50,0], u:[6.50,0], i:[7.50,0], o:[8.50,0], p:[9.50,0],
  a:[0.80,1], s:[1.85,1], d:[2.90,1], f:[3.95,1], g:[5.00,1], h:[6.05,1], j:[7.10,1], k:[8.15,1], l:[9.20,1],
  z:[1.94,2], x:[2.96,2], c:[3.98,2], v:[5.00,2], b:[6.02,2], n:[7.04,2], m:[8.06,2]
};

// Persian ISIRI 9147 coordinates normalized to 12 x 3 grid
// Row 0 (12 keys): ض ص ث ق ف غ ع ه خ ح ج چ
// Row 1 (11 keys): ش س ی ب ل ا ت ن م ک گ
// Row 2 (Shift 1.4 + 8 keys + BS 1.4 = 10.8 across 12): ظ ط ز ر ذ د پ و
var KEY_POS_FA = {
  "ض":[0.50,0], "ص":[1.50,0], "ث":[2.50,0], "ق":[3.50,0], "ف":[4.50,0], "غ":[5.50,0],
  "ع":[6.50,0], "ه":[7.50,0], "خ":[8.50,0], "ح":[9.50,0], "ج":[10.50,0], "چ":[11.50,0],

  "ش":[0.55,1], "س":[1.64,1], "ی":[2.73,1], "ب":[3.82,1], "ل":[4.91,1], "ا":[6.00,1],
  "آ":[6.00,1], "ت":[7.09,1], "ن":[8.18,1], "م":[9.27,1], "ک":[10.36,1], "گ":[11.45,1],
  "ؤ":[0.55,1], "ئ":[1.64,1],

  "ظ":[2.11,2], "ط":[3.22,2], "ز":[4.33,2], "ژ":[4.33,2], "ر":[5.44,2],
  "ذ":[6.56,2], "د":[7.67,2], "پ":[8.78,2], "و":[9.89,2]
};

// Persian letter -> [evdev keycode, shiftBool] under standard XKB `ir` (ISIRI 9147)
var FA_CHAR_CODES = {
  "ض":[16,false], "ص":[17,false], "ث":[18,false], "ق":[19,false], "ف":[20,false], "غ":[21,false],
  "ع":[22,false], "ه":[23,false], "خ":[24,false], "ح":[25,false], "ج":[26,false], "چ":[27,false],
  "ش":[30,false], "س":[31,false], "ی":[32,false], "ب":[33,false], "ل":[34,false], "ا":[35,false],
  "ت":[36,false], "ن":[37,false], "م":[38,false], "ک":[39,false], "گ":[40,false],
  "ظ":[44,false], "ط":[45,false], "ز":[46,false], "ر":[47,false], "ذ":[48,false], "د":[49,false],
  "پ":[50,false], "و":[51,false],
  "آ":[35,true],  "ؤ":[30,true],  "ئ":[31,true],  "ژ":[46,true],  "\u200c":[48,true]
};

// Frequency-ordered English vocabulary (~2,600 common everyday + web + tech + Linux/Omarchy words)
var RAW_EN = (
  // Core top-frequency English words
  "the be to of and a in that have it for not on with he as you do at this but his by from they we say her she or an will my one all would there their what so up out if about who get which go me when make can like time no just him know take people into year your good some could them see other than then now look only come its over think also back after use two how our work first well way even new want because any these give day most us " +
  "is are was were been being am has had did does doing done should must might may shall cannot cant dont doesnt didnt wont wouldnt shouldnt couldnt isnt arent wasnt werent havent hasnt hadnt youre theyre ive youve weve theyve ill youll hell shell theyll im hes shes thats whats whos heres theres lets " +
  "hello hi hey thanks thank please sorry yes yeah yep nope ok okay sure great awesome nice cool amazing fantastic wonderful perfect love hate need try tried trying keep kept put set run running ran open close start stop restart reboot shutdown lock unlock sleep wake show hide toggle pin unpin drag move resize swipe tap click press hold scroll zoom " +
  // Everyday websites, apps, brands & AI/tech terms (high priority!)
  "google gmail youtube github gitlab reddit wikipedia amazon apple microsoft nvidia amd intel lenovo samsung android iphone ipad macbook windows linux ubuntu fedora debian arch omarchy hyprland wayland quickshell chrome chromium firefox brave safari discord telegram whatsapp instagram twitter facebook linkedin tiktok spotify netflix twitch steam openai chatgpt claude anthropic gemini deepseek llama ollama python javascript typescript golang rust docker kubernetes vscode cursor notion figma slack zoom uber lyft airbnb paypal stripe venmo shopify cloudflare vercel netlify heroku aws azure gcp " +
  "email mail website web page link url domain search browse browser browsers download upload sync share post tweet comment reply like follow subscribe stream watch listen play pause skip next prev repeat shuffle mute unmute volume brightness contrast nightlight darkmode wallpaper theme font icon widget plugin extension update upgrade install installer uninstall remove delete reset restore backup clone fork pull push commit merge rebase branch checkout stash diff log status issue review deploy release build compile debug test bench profile trace launcher manager editor viewer reader writer player helper assistant developer engineer designer calculator translator messenger notebook " +
  // Devices, hardware & computing
  "tablet laptop phone mobile desktop computer machine device hardware software firmware kernel driver module sensor camera speaker speakers mic microphone headphone headphones earbuds bluetooth wifi wireless hotspot router modem ethernet cable usb hdmi display monitor screen panel pixel resolution refresh rate battery power charge charger charging adapter voltage watt temp thermal fan cooling cpu gpu ram memory disk ssd nvme storage partition filesystem mount unmount boot bootloader fastboot recovery flash image backup " +
  "keyboard keycap mouse trackpad touchpad cursor pointer pen stylus touch finger gesture swipe tap doubleclick scroll drag drop copy paste cut undo redo select focus window windows workspace workspaces monitor split tile tiling float floating stack scrolling fullscreen maximize minimize close dock bar tray menu drawer popup dialog modal toast notification alert badge " +
  "terminal console shell bash zsh fish tmux vim neovim nano emacs grep sed awk curl wget ssh scp rsync ping traceroute nmap netstat ipconfig ifconfig systemd journalctl systemctl pacman yay flatpak snap apt brew pip npm yarn pnpm cargo make cmake gcc clang llvm gdb strace sudo root admin user group permission chmod chown cron daemon socket port host proxy tunnel vpn tailscale wireguard firewall " +
  "code coding program programming script function method class object struct enum interface type variable const let var array list map dict set queue stack tree graph node edge loop while break continue return yield async await promise thread process mutex lock channel buffer stream file files folder directory path read write append seek flush parse format serialize json yaml toml xml html css sql query table index schema migrate model view controller route handler middleware server client request response header body status token auth oauth login logout signup signin register verify session cookie cache redis postgres mysql sqlite mongo kafka graphql rest grpc api sdk cli gui tui " +
  // Common nouns: people, places, daily life
  "time person year way day thing man world life hand part child eye woman place work week case point government company number group problem fact people water room mother area money story month lot right study book eye job word business issue side kind head house service friend father power hour game line end member law car city community name president team minute idea kid body information back parent face others level office door health art war history party result change morning reason research girl guy moment air teacher force education foot boy age policy everything process music market sense nation plan college interest death experience effect use class control care field development role effort rate heart drug leader light voice wife whole police mind finally report decision son view relationship town road arm difference value building action model season society tax director position player record paper space ground form event official matter center couple site project activity star table need court american oil situation cost industry figure street image phone data picture practice piece land product doctor wall patient worker news test movie north love support message computer type attention film tree source organization hair look century evidence window culture chance brother energy period course summer plant opportunity term letter condition choice rule daughter administration south husband congress floor campaign material population call economy hospital church close risk fire future defense security bank west sport board subject officer rest behavior performance top goal second bed order author blood agency nature color store sound movement page race concern series language response animal factor decade article shoot east artist scene stock career despite central eight thus treatment beyond happy exactly protect approach lie size dog fund serious occur media ready sign thought list individual simple quality pressure accept answer resource identify left meeting determine prepare disease whatever success argue cup particularly amount ability staff recognize indicate character growth loss degree attack region television box training pretty trade deal election everybody physical lay general feeling standard bill message fail outside arrive analysis benefit name sex forward lawyer present section environmental glass answer skill sister pm professor operation financial crime stage compare authority miss design sort act ten knowledge gun station blue strategy clearly discuss indeed truth song example democratic check environment leg dark various rather laugh guess executive set study prove hang entire rock forget claim remove manager enjoy network legal religious cold form final main science green memory card above seat cell establish nice trial expert spring firm democrat radio visit management avoid imagine tonight huge ball finish yourself theory impact respond statement maintain charge popular traditional onto reveal direction weapon employee cultural contain peace head control base pain apply play measure wide shake fly interview manage chair fish particular camera structure politics perform bit weight suddenly discover candidate top production treat trip evening affect inside conference unit style adult worry range mention deep edge specific writer trouble necessary throughout challenge fear shoulder institution middle sea dream bar beautiful property instead improve stuff detail method somebody magazine hotel soldier reflect heavy sexual cause bag heat fall marriage tough sing surface purpose exist pattern whom skin agent owner machine gas generation commercial address cancer item reality coach yard beat violence total tend investment discussion finger garden notice collection modern task partner positive civil kitchen consumer shot budget wish painting scientist safe agreement capital mouth nor victim newspaper instead threat responsibility smile attorney score account interesting audience rich dinner figure vote western relate travel debate prevent citizen majority none front born admit senior assume wind key professional mission fast alone customer suffer speech successful option participant southern fresh eventually forest video global senate reform access restaurant judge publish cost relation like release own bird opinion credit critical corner concerned recall version stare safety effective neighborhood original act troop income directly hurt species immediately track basic strike sky freedom absolutely plane nobody achieve object attitude labor refer concept client powerful perfect nine therefore conduct announce conversation examine touch please attend completely vote variety sleep turn involved investigation nuclear researcher press conflict spirit experience replace british encourage argument by once camp brain feature afternoon dozen possibility along insurance department battle beginning date generally african very sorry crisis complete fan stick define easily hole element vision status normal chinese ship solution stone slowly scale university introduce driver attempt park spot lack ice boat drink sun distance wood handle truck return mountain survey supposed tradition winter village soviet refuse sales roll communication run screen gain resident hide gold club future potential increase middle european presence independent district shape reader contract crowd christian express apartment willing strength previous band obviously horse interested target prison ride guard terms demand reporter deliver text share tool wild vehicle observe flight inside facility understanding average emerge advantage quick light leadership pound basis bright guest sample contribute tiny block set protection settle feed collect additional highly identity title mostly lesson faith river promote living count unless marry tomorrow technique path ear shop folk order principle survive lift border competition jump gather limit fit claim cry equipment worth associate critic warm aspect result insist failure annual french christmas comment responsible affair approach until procedure regular interesting captain suggest " +
  // Common verbs & conjugations
  "be is am are was were been being have has had having do does did done doing say says said saying go goes went gone going get gets got gotten getting make makes made making know knows knew known knowing think thinks thought thinking take takes took taken taking see sees saw seen seeing come comes came coming want wants wanted wanting look looks looked looking use uses used using find finds found finding give gives gave given giving tell tells told telling work works worked working call calls called calling try tries tried trying ask asks asked asking need needs needed needing feel feels felt feeling become becomes became becoming leave leaves left leaving put puts putting mean means meant meaning keep keeps kept keeping let lets letting begin begins began begun beginning seem seems seemed seeming help helps helped helping talk talks talked talking turn turns turned turning start starts started starting might show shows showed shown showing hear hears heard hearing play plays played playing run runs ran running move moves moved moving live lives lived living believe believes believed believing hold holds held holding bring brings brought bringing happen happens happened happening write writes wrote written writing provide provides provided providing sit sits sat sitting stand stands stood standing lose loses lost losing pay pays paid paying meet meets met meeting include includes included including continue continues continued continuing set sets setting learn learns learned learning change changes changed changing lead leads led leading understand understands understood understanding watch watches watched watching follow follows followed following stop stops stopped stopping create creates created creating speak speaks spoke spoken speaking read reads reading allow allows allowed allowing add adds added adding spend spends spent spending grow grows grew grown growing open opens opened opening walk walks walked walking win wins won winning offer offers offered offering remember remembers remembered remembering love loves loved loving consider considers considered considering appear appears appeared appearing buy buys bought buying wait waits waited waiting serve serves served serving die dies died dying send sends sent sending expect expects expected expecting build builds built building stay stays stayed staying fall falls fell fallen falling cut cuts cutting reach reaches reached reaching kill kills killed killing remain remains remained remaining suggest suggests suggested suggesting raise raises raised raising pass passes passed passing sell sells sold selling require requires required requiring report reports reported reporting decide decides decided deciding pull pulls pulled pulling break breaks broke broken breaking explain explains explained explaining hope hopes hoped hoping develop develops developed developing carry carries carried carrying drive drives drove driven driving thank thanks thanked thanking receive receives received receiving agree agrees agreed agreeing support supports supported supporting hit hits hitting produce produces produced producing cover covers covered covering catch catches caught catching draw draws drew drawn drawing choose chooses chose chosen choosing " +
  "fix fixes fixed fixing check checks checked checking test tests tested testing edit edits edited editing save saves saved saving load loads loaded loading connect connects connected connecting disconnect disconnects disconnected disconnecting enable enables enabled enabling disable disables disabled disabling refresh refreshes refreshed refreshing switch switches switched switching swap swaps swapped swapping pick picks picked picking drop drops dropped dropping grab grabs grabbed grabbing slide slides slid sliding glide glides glided gliding type types typed typing print prints printed printing scan scans scanned scanning search searches searched searching filter filters filtered filtering sort sorts sorted sorting order orders ordered ordering " +
  // Adjectives, adverbs, prepositions, numbers, time, food, personal words
  "good better best bad worse worst big bigger biggest small smaller smallest large larger largest long longer longest short shorter shortest high higher highest low lower lowest fast faster fastest slow slower slowest quick quicker quickest easy easier easiest hard harder hardest simple simpler simplest complex clean cleaner cleanest dirty hot hotter hottest cold colder coldest warm warmer warmest cool cooler coolest bright brighter brightest dark darker darkest light lighter lightest heavy heavier heaviest soft softer softest loud louder loudest quiet quieter quietest smooth smoother smoothest sharp sharper sharpest rough slippery sticky flat round square wide narrow thick thin deep shallow empty full half whole complete partial ready busy free open closed active inactive live dead real fake true false right wrong correct exact rough sure certain maybe perhaps probably possibly definitely obviously clearly actually basically literally honestly seriously simply directly immediately automatically manually completely totally nearly almost enough quite very really super pretty rather fairly slightly somewhat extremely incredibly " +
  "today tomorrow yesterday tonight morning afternoon evening night midnight noon week weekend month year decade century hour minute second moment now later soon early late always never sometimes often usually rarely seldom already still yet again ever forever daily weekly monthly yearly " +
  "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty thirty forty fifty sixty seventy eighty ninety hundred thousand million billion first second third fourth fifth sixth seventh eighth ninth tenth last next previous current recent modern ancient " +
  "red orange yellow green blue indigo violet purple pink brown black white gray grey silver gold cyan teal amber rose emerald sky slate zinc stone " +
  "coffee espresso latte cappuccino mocha americano tea matcha water juice soda milk bread toast butter cheese egg eggs chicken beef fish rice pasta pizza burger sandwich salad soup fruit apple banana berry orange grape lemon mango cake cookie chocolate sugar salt pepper honey cream ice cafe bakery diner bar kitchen menu order cup mug glass plate bowl spoon fork knife " +
  "where why how what when which whose whom while until before after since during through between among under above below around near far inside outside without within against across along behind beside beyond toward towards into onto upon over under off out down up away here there everywhere somewhere anywhere nowhere " +
  "arash iran persian farsi kurdish kurdistan sanandaj tehran oklahoma norman chicago illinois texas california seattle boston york london berlin tokyo grayowl grayowlcoffee greenman cafe weather forecast map maps calendar clock timer alarm note notes reminder todo journal paper thesis research lab university professor student class course exam homework lecture slide slides pdf doc docs sheet sheets"
).split(/\s+/);

// Rich frequency-ordered Persian vocabulary (~700 everyday + tech + places + verbs)
var RAW_FA = (
  "سلام خوبی چطوری ممنون مرسی تشکر خواهش بله آره نه خیر باشه حتما لطفا ببخشید خداحافظ فعلا درود چخبر چخبرا " +
  "من تو او ما شما آنها ایشان خود خودم خودت خودش خودمان خودتان خودشان این آن همین همان همه هیچ یکی چند خیلی کم زیاد بیشتر کمتر " +
  "هست نیست بود نبود شده میشه نمیشه باید نباید میخواهم میخوام میرم میام دارم ندارم کردم نکردم میکنم نمیکنم میدونم نمیدونم میگم میگی میگه " +
  "گفت گفتم گفتی دید دیدم دیدی رفت رفتم رفتی آمد آمدم آمدی اومد اومدم داد دادم گرفت گرفتم نوشت نوشتم خواند خواندم خوند خوندم خورد خوردم زد زدم شد شدم " +
  "امروز فردا دیروز امشب دیشب صبح ظهر عصر شب الان حالا بعدا قبلا همیشه هرگز گاهی هنوز دوباره زود دیر همین الان " +
  "ساعت دقیقه ثانیه روز هفته ماه سال وقت زمان تاریخ تقویم شنبه یکشنبه دوشنبه سه‌شنبه چهارشنبه پنجشنبه جمعه " +
  "کجا کی چرا چطور چجوری چقدر چی چه کدام کدامیک چیکار کجایی چطوری " +
  "خانه خونه اتاق آشپزخانه حیاط کار دفتر شرکت دانشگاه مدرسه کلاس درس امتحان پروژه مقاله تحقیق پایان نامه آزمایشگاه شهر روستا کشور دنیا جهان زندگی " +
  "خانواده مادر پدر مامان بابا برادر خواهر دوست دوستان رفیق همسر شوهر زن مرد پسر دختر بچه کودک نوزاد معلم استاد دانشجو پزشک دکتر مهندس " +
  "سنندج کردستان تهران اصفهان شیراز تبریز مشهد اهواز کرج رشت ایران آمریکا شیکاگو اکلاهما نیویورک لندن اروپا آسیا آرش " +
  "تبلت لپتاپ گوشی موبایل کامپیوتر رایانه صفحه نمایشگر لمسی کیبورد صفحه کلید قلم ماوس صدا بلندگو اسپیکر میکروفون هدفون دوربین " +
  "اینترنت وایفای بلوتوث شبکه سرور رمز پسورد کاربر حساب کاربری سیستم عامل برنامه اپلیکیشن نرم افزار سخت افزار فایل پوشه سند عکس تصویر فیلم ویدیو موسیقی آهنگ پادکست " +
  "گوگل یوتیوب جیمیل گیتهاب تلگرام واتساپ اینستاگرام توییتر کروم فایرفاکس لینوکس اوبونتو آرچ پایتون جاوا اسکریپت کد برنامه نویسی هوش مصنوعی " +
  "تنظیمات قفل باز بسته روشن خاموش شارژ باتری برق نور روشنایی سرعت کیفیت تصویر رزولوشن حافظه رم پردازنده دیسک ذخیره پشتیبان " +
  "خوب عالی فوق العاده قشنگ زیبا جالب باحال خوشگل نازنین بد زشت سخت دشوار آسان راحت ساده پیچیده بزرگ کوچک بلند کوتاه پهن باریک جدید قدیم نو کهنه سریع تند آرام کند " +
  "درست صحیح غلط اشتباه راست چپ بالا پایین وسط میانه جلو عقب داخل درون بیرون خارج کنار پهلو روی زیر بین نزدیک دور پر خالی سبک سنگین گرم سرد داغ خنک تر خشک " +
  "آب چای قهوه نسکافه کاپوچینو شیر آبمیوه نوشابه غذا ناهار شام صبحانه نان برنج مرغ گوشت ماهی کباب خورشت سالاد سوپ میوه سیب موز پرتقال انار هندوانه شیرین شور تند ترش تلخ " +
  "کتاب دفتر خودکار مداد میز صندلی تخت پتو بالش لباس پیراهن شلوار کفش کلاه عینک ساعت کیف کلید در پنجره دیوار سقف کف ماشین خودرو اتوبوس قطار هواپیما دوچرخه موتور خیابان کوچه میدان پل پارک کافه رستوران فروشگاه بازار مغازه بانک بیمارستان داروخانه " +
  "یک دو سه چهار پنج شش هفت هشت نه ده یازده دوازده سیزده چهارده پانزده شانزده هفده هجده نوزده بیست سی چهل پنجاه شصت هفتاد هشتاد نود صد دویست پانصد هزار میلیون میلیارد " +
  "اول دوم سوم چهارم پنجم ششم هفتم هشتم نهم دهم آخر بعدی قبلی فعلی کنونی " +
  "رنگ سفید سیاه مشکی خاکستری قرمز سرخ آبی سبز زرد نارنجی بنفش صورتی قهوه ای طلایی نقره ای روشن تیره " +
  "هوا آفتاب باران برف باد ابر آسمان خورشید ماه ستاره دریا کوه جنگل درخت گل گیاه رودخانه حیوان گربه سگ پرنده " +
  "فقط یعنی ولی اما اگر چون زیرا برای درباره بدون همراه مثل مانند خیلی خوبه عالیه باشه مرسی واقعاً جدا حتماً تقریباً کاملاً مستقیماً سریعاً " +
  "پیام پیامک ایمیل تماس زنگ چت گفتگو گروه کانال لینک آدرس سایت وبسایت جستجو دانلود آپلود نصب حذف پاک ویرایش ذخیره ارسال دریافت کپی چسباندن برش بازگشت جلو عقب بستن باز کردن " +
  "کار میکنه کار نمیکنه درست شد درست کن لطفا چک کن نگاه کن ببین بفرست بگیر بذار بردار بیار ببر بزن بگو بخون بنویس صبر کن وایسا بیا برو " +
  "مشکل خطا ارور باگ آپدیت بروزرسانی نسخه جدید قدیم تست آزمایش بررسی تایید موفقیت شکست انجام شد تمام شد آماده است منتظر بمانید " +
  "چشم دست پا سر صورت مو گوش بینی دهان دندان قلب دل روح ذهن فکر خیال رویا امید عشق محبت دوستی شادی غم خنده گریه خسته خواب بیدار گرسنه تشنه سالم بیمار " +
  "پول قیمت هزینه ارزان گران رایگان خرید فروش پرداخت سفارش تحویل حساب کارت بانکی " +
  "فارسی انگلیسی کردی عربی فرانسوی آلمانی زبان ترجمه معنی کلمه جمله متن پاراگراف خط فونت وزیر"
).split(/\s+/);

var SAMPLES = 24;

function resample(pts, n) {
  if (!pts || pts.length === 0) return [];
  if (pts.length === 1) {
    var single = [];
    for (var k = 0; k < n; k++) single.push(pts[0]);
    return single;
  }
  var dists = [0];
  var total = 0;
  for (var i = 1; i < pts.length; i++) {
    var dx = pts[i][0] - pts[i - 1][0];
    var dy = pts[i][1] - pts[i - 1][1];
    total += Math.sqrt(dx * dx + dy * dy);
    dists.push(total);
  }
  if (total < 1e-4) {
    var same = [];
    for (var s = 0; s < n; s++) same.push(pts[0]);
    return same;
  }
  var out = [];
  var seg = 0;
  for (var j = 0; j < n; j++) {
    var target = (j / (n - 1)) * total;
    while (seg < dists.length - 2 && dists[seg + 1] < target) seg++;
    var span = dists[seg + 1] - dists[seg];
    var t = span > 1e-6 ? (target - dists[seg]) / span : 0;
    out.push([
      pts[seg][0] + (pts[seg + 1][0] - pts[seg][0]) * t,
      pts[seg][1] + (pts[seg + 1][1] - pts[seg][1]) * t
    ]);
  }
  return out;
}

function normalizeShape(pts) {
  var n = pts.length;
  var cx = 0, cy = 0;
  for (var i = 0; i < n; i++) { cx += pts[i][0]; cy += pts[i][1]; }
  cx /= n; cy /= n;
  var scale = 0;
  for (var j = 0; j < n; j++) {
    var dx = pts[j][0] - cx;
    var dy = pts[j][1] - cy;
    scale += dx * dx + dy * dy;
  }
  scale = Math.sqrt(scale / n);
  if (scale < 0.35) scale = 0.35;
  var out = [];
  for (var k = 0; k < n; k++) {
    out.push([(pts[k][0] - cx) / scale, (pts[k][1] - cy) / scale]);
  }
  return out;
}

function buildTemplates(rawList, keyPos) {
  var seen = {};
  var out = [];
  for (var i = 0; i < rawList.length; i++) {
    var w = rawList[i].trim();
    if (w.length < 2 || seen[w]) continue;
    var pts = [];
    var ok = true;
    for (var c = 0; c < w.length; c++) {
      var p = keyPos[w.charAt(c)];
      if (!p) { ok = false; break; }
      if (pts.length === 0 || pts[pts.length - 1][0] !== p[0] || pts[pts.length - 1][1] !== p[1]) {
        pts.push(p);
      }
    }
    if (!ok || pts.length < 1) continue;
    seen[w] = true;
    var sampled = resample(pts, SAMPLES);
    var pathLen = 0;
    for (var l = 1; l < pts.length; l++) {
      var dx = pts[l][0] - pts[l - 1][0];
      var dy = pts[l][1] - pts[l - 1][1];
      pathLen += Math.sqrt(dx * dx + dy * dy);
    }
    out.push({
      word: w,
      first: w.charAt(0),
      last: w.charAt(w.length - 1),
      rank: out.length,
      waypoints: pts,
      pathLen: pathLen,
      pts: sampled,
      shape: normalizeShape(sampled)
    });
  }
  return out;
}

var TEMPLATES_EN = buildTemplates(RAW_EN, KEY_POS_EN);
var TEMPLATES_FA = buildTemplates(RAW_FA, KEY_POS_FA);

function dist2(a, b) {
  var dx = a[0] - b[0];
  var dy = a[1] - b[1];
  return dx * dx + dy * dy;
}

// Monotonic ordered waypoint error: measures how faithfully the user's swipe
// visited each key of the candidate word IN ORDER.
function waypointError(sampled, waypoints) {
  var m = waypoints.length;
  var n = sampled.length;
  if (m <= 2) return 0;
  var sum = 0;
  var prevIdx = 0;
  for (var k = 1; k < m - 1; k++) {
    var wp = waypoints[k];
    var bestD = 999;
    var bestIdx = prevIdx;
    // Allow searching from prevIdx onward (preserving letter order)
    for (var j = prevIdx; j < n; j++) {
      var dx = sampled[j][0] - wp[0];
      var dy = sampled[j][1] - wp[1];
      var d = Math.sqrt(dx * dx + dy * dy);
      if (d < bestD) {
        bestD = d;
        bestIdx = j;
      }
    }
    sum += bestD;
    prevIdx = bestIdx;
  }
  return sum / (m - 2);
}

function cleanSwipePath(pts) {
  if (!pts || pts.length < 2) return pts || [];
  // 1. Spatial decimation: strip capacitive micro-jitter (< 0.14 key-widths)
  var dec = [pts[0]];
  for (var i = 1; i < pts.length - 1; i++) {
    var last = dec[dec.length - 1];
    var dx = pts[i][0] - last[0];
    var dy = pts[i][1] - last[1];
    if (dx * dx + dy * dy >= 0.02) dec.push(pts[i]);
  }
  dec.push(pts[pts.length - 1]);
  if (dec.length < 3) return dec;
  // 2. Mild 3-point smoothing on interior points (preserves exact start & end!)
  var sm = [dec[0]];
  for (var j = 1; j < dec.length - 1; j++) {
    sm.push([
      dec[j - 1][0] * 0.2 + dec[j][0] * 0.6 + dec[j + 1][0] * 0.2,
      dec[j - 1][1] * 0.2 + dec[j][1] * 0.6 + dec[j + 1][1] * 0.2
    ]);
  }
  sm.push(dec[dec.length - 1]);
  return sm;
}

function matchSwipe(normPts, firstKey, lastKey, isPersian) {
  if (!normPts || normPts.length < 2) return [];
  var cleaned = cleanSwipePath(normPts);
  var templates = isPersian ? TEMPLATES_FA : TEMPLATES_EN;
  var keyPos = isPersian ? KEY_POS_FA : KEY_POS_EN;
  var sampled = resample(cleaned, SAMPLES);
  var shape = normalizeShape(sampled);
  var pStart = cleaned[0];
  var pEnd = cleaned[cleaned.length - 1];

  var swipeLen = 0;
  for (var i0 = 1; i0 < sampled.length; i0++) {
    var sdx = sampled[i0][0] - sampled[i0 - 1][0];
    var sdy = sampled[i0][1] - sampled[i0 - 1][1];
    swipeLen += Math.sqrt(sdx * sdx + sdy * sdy);
  }

  var best = [];
  for (var i = 0; i < templates.length; i++) {
    var tpl = templates[i];
    var fp = keyPos[tpl.first];
    var lp = keyPos[tpl.last];
    if (!fp || !lp) continue;

    var ds2 = dist2(pStart, fp);
    var de2 = dist2(pEnd, lp);
    // Prune candidates starting/ending > ~1.85 keys away from finger endpoints
    if (ds2 > 3.5 || de2 > 3.5) continue;

    // Channel 1: Absolute location error across 24 resampled points
    var locSum = 0;
    // Channel 2: Normalized shape error (handles shifted/compact glides)
    var shpSum = 0;
    for (var s = 0; s < SAMPLES; s++) {
      var ldx = sampled[s][0] - tpl.pts[s][0];
      var ldy = sampled[s][1] - tpl.pts[s][1];
      locSum += Math.sqrt(ldx * ldx + ldy * ldy);
      var hdx = shape[s][0] - tpl.shape[s][0];
      var hdy = shape[s][1] - tpl.shape[s][1];
      shpSum += Math.sqrt(hdx * hdx + hdy * hdy);
    }
    var locErr = locSum / SAMPLES;
    var shpErr = shpSum / SAMPLES;

    // Channel 3: Ordered intermediate waypoint accuracy
    var wpErr = waypointError(sampled, tpl.waypoints);

    // Channel 4: Path length ratio penalty (prevents short 2-key words matching long loops)
    var lenRatio = Math.abs(swipeLen - tpl.pathLen) / Math.max(2.0, Math.max(swipeLen, tpl.pathLen));

    // Combined score (lower is better)
    var score =
      locErr * 1.00 +
      shpErr * 0.42 +
      wpErr  * 0.55 +
      Math.sqrt(ds2) * 0.65 +
      Math.sqrt(de2) * 0.65 +
      lenRatio * 0.45 +
      Math.log(1 + tpl.rank / 80.0) * 0.08;

    // Strong anchor reward when finger started/ended on the exact letter
    if (tpl.first === firstKey) score -= 0.35;
    if (tpl.last === lastKey)   score -= 0.30;

    best.push({ word: tpl.word, score: score });
  }

  best.sort(function(a, b) { return a.score - b.score; });
  var out = [];
  for (var k = 0; k < Math.min(4, best.length); k++) {
    if (best[k].score < 2.8) out.push(best[k].word);
  }
  return out;
}
