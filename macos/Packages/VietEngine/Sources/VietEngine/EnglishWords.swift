import Foundation

/// Từ tiếng Anh mà khi gõ Telex sẽ thành thứ không phải tiếng Việt (`data` → `dât`, `issue` → `isue`), để trả lại đúng phím gốc.
///
/// Danh sách được lọc bằng từ điển tiếng Anh và tiếng Việt của macOS: chỉ giữ từ mà kết quả ghép dấu KHÔNG phải từ tiếng Việt.
/// Từ nhập nhằng (`car`/`cả`, `of`/`ò`, `list`/`lít`) cố ý không có ở đây; người dùng đổi bằng phím khôi phục.
/// Cũng đã bỏ các phím trùng từ tiếng Việt mà từ điển thiếu: pow (pơ mu), pacs (Pác Bó), sins (Sín Thầu)…
/// Bản C# (`EnglishWords.cs`) phải có cùng danh sách; `RegressionTests` xuất mọi từ thành vector để kiểm tra.
enum EnglishWords {
    /// So khớp nguyên từ: dạng thêm `s` có thể lại là từ tiếng Việt (`keep` → `kêp` nhưng `keeps` → `kếp`).
    static let plain = words("""
    ajar amoroso amorosos awkward awkwarder awkwardly awns baas baps barm bays beech beefeater beefed beet berms beseech
    beseeched beseecher beseeches beseem beseemed beseeming beseems bias bings bins bireme boar boars boas boast boats
    booms boot bora boras borax bore bores born borsch bosom bowwood boxer boxers bugleweed bums bury busy buys carefree
    caw caws chaps charm charms chars chasm chaw chaws cheep cheeps cheer cheered cheerer cheerers cheese cheesed
    cheeses chias chics chore chosen churns coast coats coax coco coleseed compeered conferee conferees coop coot core
    cores corm corsair corsairs corse corset cosec cosech coset cox coxes dada dadas daps darn data datas daw dawns daws
    deeded deem deems deep deeps deference deferent deferents defuse defused deme demes dene dens dense deseed deseeded
    deseeder deseeds desexed desexes diaereses dienes dieted dimd dings dins dirts disc dits doer doers does doest donor
    donors dons doom dooms door doors dorado dorados dosa dose dosed dots downs downswing downward downwards downwind
    dups dura durn dux er ere esters ex exerts gams gangs ganja ganjas gats gaur gaurs geese gins goats goer goers goes
    gongs goofs goons goos gore gores gorse gos gown gowns guar guars gums guns guys gyms gyps hangars harm haw hawkweed
    hawkweeds haws heme hemes hems her heres herpes hertz hex hexers hexes hims hoary hoax hoer hoers hoes honors hooch
    hoop hoops hoot horns horse hose interfere ism kedgeree kedgerees keens keep kern kernes kings lams larks law lawns
    laws leech leered leers lees leet lenser lepers liar liars lira liras loams loans lochs loon loop loot lora loran
    lore loser lynx macaw maharaja maharajas major manga mangas maps masa maw maws meet megafarad memes mere mete mins
    minx moans moats monos mooch moons moorfowl moot mora moras moray morays more mores morn moron morons morse mungs
    murexes myst nana naps naw niece nieces nips nix noes noir noons nori norm norms nose nuns oar octoroon octoroons
    ons orang overexert overfeed overfeeds oversee overseen overseer overseers oversees oversewed ox oxen pair pairs
    pans papa papas papaw papaws paps para param params parang paras pari parma pars parts past pats paw pawn pawns paws
    pax pays peen peens peep peeps peer peered peers pees penes pens peps per perches perfuse perjure perjures perm
    perms perts peruse peruser perusers peso pest pesters peters pets phonos phons photo phots pics piece piecers pieces
    pierces pings pioneered pips pits pix poco poems poets pokeweed pokeweeds pongs pons pooch poof poofs poop poops
    poor pops pore pores ports pose poser posers post pots powwow powwowed powwows pox poxes puja puns pups puree purees
    pursy puts pyrene pyx quartz queens queer queered queerer quern queue queues quiesce quips quos raja rajas rapeseed
    rapeseeds rasa rata raw raws reefed reefer reefers referee refereed referees reference referenda referent referents
    refreeze refreezes refuser reps reseed reseeded reseeds rims rings roams roans roar roars roast roes roofs rooms
    root rosary rose saw saws says seem seems seep seers sees seps seres serfs sexes sings sirs sis soaps soar soars
    sofa sofas soon soot sops sore sores sums surfy tapa tara taras taw taws techs teems tenges tens term tern terns
    tete thaw thaws themes thens therm therms things thongs thons thorn thorns those tics tings tongs tons toot tore
    torn toto townward townwards trays trees triene trienes trims trips trireme triremes troop troops tryst tufa tuns
    tureen tureens turns tux tyts underfeed unfreeze unfreezes urns vajra vajras vasa veep veeps veer veered verser
    vespers vexer vims war waterweed wax waxwing waxwings waxwork waxworks webwork webworks webworm webworms werewolf
    westward westwards wherewith whew whewed whews whipworm whipworms whirlwind whitewall whitewash whitewood wi
    widthwise wigwag wigwagger wigwags wigwam wigwams williwaw williwaws windward windwards wirework wireworks wireworm
    wireworms wis witchweed wow wows wristwork yeees
    """)

    /// Từ có phím dấu lặp đôi (ss, ff, rr). Gõ lặp là thao tác hủy dấu nên không thể dùng quy tắc chung: người dùng cũng cố ý
    /// gõ `tesst` để ra `test`. Không thêm từ mà bản bỏ bớt một chữ cũng thông dụng: off → of, ass → as, hiss → his.
    static let doubled = words("""
    abbess aberrance aberrancy aberrant aberration aberrational abhorrence abhorrent abhorrer abhorring abjectness
    abortiveness abruptness abscess abscissa abscissae abscission absoluteness absorbedness abstractness abstruseness
    absurdness abusiveness abyss abyssal access accessaries accessary accessibilities accessibility accessible
    accessibly accessional accessioned accessioning accessorial accessories accessorily accessoriness accessory
    accurateness accursedness acidness acridness across activeness actress acupressure acuteness adaptedness
    adaptiveness address addressee adeptness adequateness adhesiveness admirableness admissibilities admissibility
    admissible admissibly admission admissive adorableness adpressed adroitness adulteress adultness adventuress
    adverseness advisableness affa affabilities affability affable affably affair affect affectation affectedly
    affectedness affectingly affectional affectionate affectioned affectioning affectively affectivity affenpinscher
    afferent affiance affiant affidavit affiliate affine affinities affinity affirm affirmably affirmation affirmative
    affix affixation afflatus afflict afflictively affluence affluent afflux afford afforest afforestation affray
    affricate affright affront aftereffect agedness ageless agelessnesses aggregateness aggress aggressive aggrievedness
    agileness agreeableness aguishness aimless aimlessnesses airiness airless airsickness airtightness airworthiness
    albatross alertness alikeness aliveness allowableness allusiveness almightiness aloneness aloofness alterableness
    alternateness altissimo amass amazedness ambassador ambassadorial ambassadress ambiguousness ambitiousness
    amenableness amenorrhea amenorrhoea amiableness amicableness amiss amorousness amorphousness ampleness amusingness
    analogousness ancestress anchoress ancientness angriness angularness animateness annoyingness anomalousness
    anonymousness answerless anticorrosion anticorrosive antimacassar antiqueness anxiousness apartness apishness
    apparentness appositeness appressed aptness arbitrariness archduchess archness arduousness aridness armless
    aromaticness arrack arraign arrange arrant arras array arrear arrearage arrest arrestee arrestingly arrhythmia
    arrhythmic arrhythmical arris arrival arrive arrogance arrogant arrogate arrow arrowhead arrowroot arrowy arroyo
    artfulness artiness artless artlessnesses ashiness assagai assai assail assailant assassin assassinate assault assay
    assed assegai assemblage assemble assemblies assembly assemblyman assent assentingly assentiveness assert assertible
    assertional assertively assertiveness asses assess assessorial asset asseverate assibilate assiduities assiduity
    assiduous assign assignability assignably assignation assignee assimilable assimilate assimilatory assist assistance
    assistant assistantship assize associability associable associate associateship associational associatively
    assonance assonant assonantal assonate assort assortative assuage assumably assume assumedly assumings assumption
    assumptive assurance assure assuredly assuredness assureds assuringly astuteness atrociousness attentiveness
    audaciousness audibleness augustness aureateness austereness authoress availableness averrable averseness awareness
    awayness awesomeness awfulness awkwardness babassu babyishness backcross backless backwardness badness baff baffle
    bafflingly bagasse bagginess bailiff balancedness baldness balefulness balminess baneberries baneberry barbarousness
    barberries barberry barbless barefacedness bareness baroness barrack barracoon barracuda barrage barramundi barranca
    barrator barratries barratrous barratry barrel barrelhead barren barrennesses barrette barricade barrier barrio
    barrister barroom barrow baseless baseness bashfulness basset bassinet bassist basso bassoon bassoonist basswood
    bawdinesses bayberries bayberry bearberries bearberry beardlessness bearishness beastliness beauteousness
    beautifulness becomingness beefiness beggarliness begorra belatedness bellicoseness benefactress benightedness
    berried berries berry berrylike bessemer betweenness bibulousness biff bigness bilateralness bilberries bilberry
    biliousness billowiness bindingness birr bissextile bitterness bitterroot bizarre bizarrenesses boastfulness
    bodiless bogginess bogusness boldness boneless boniness bonniness bookishness boorishness bootless booziness
    borderless boringness borrow borrowings boskiness boss bossies bossiness bossism bossy bottomless bouffant
    bouillabaisse boundedness boundless bounteousness bountifulness bowleggedness boyishness boysenberries boysenberry
    buff buffalo buffer buffet bufflehead buffoon buffooneries buffoonery buffoonish bugginess bugloss bulginess
    bulkiness bullishness bumpiness bumptiousness bunchberries bunchberry bunchiness burgess burliness burrawang burred
    burrer burring burrito burro burrow burrs bushiness business businesslike businessman businesswoman busyness
    butteriness buttonless buttress buxomness bypass byssal byssinosis caddishness caffeine caisson caitiff callousness
    callowness calmness camass candidness candleberries candleberry canniness canoness cantingness capableness
    capaciousness captiousness carbonless carcass carefulness careless caress caressingly caressively carless carnassial
    carrack carrageen carrel carriage carriageway carried carrier carries carrion carronade carrot carrotwood carroty
    carrousel carry carryall carryings cassation casserole cassia cassis cassiterite cassock cassowaries cassowary
    casteless castoff casualness catarrh catarrhal catarrhine catarrhous catchiness cattiness cattishness causeless
    cautiousness cavalierness cavesson ceaseless cess cessation cesspit cesspool chaff chaffered chafferer chaffering
    chaffinch chaffweed chaffy chalkiness changefulness changeless chaparral characterless chariness charmless charred
    charrs chartless chassepot chasseur chassis chasteness chattiness chauffeur cheapness checkerberries checkerberry
    checkoff cheekiness cheerfulness cheeriness cheerless cheesiness cherries cherry chess chessboard chessman chessmen
    chestiness chicness chiffon chiffonier chifforobe childishness childless childlikeness chilliness chillness
    chinaberries chinaberry chinless chirpiness chirr chirrup chirrupy choiceness chokeberries chokeberry chokecherries
    chokecherry chubbiness chuff chunkiness churchiness churchless churchliness churlishness churr circularness
    cirrhosis cirrhotic cirri cirrus cissoid citizeness civilizedness civilness class classic coarseness coassignee
    coatless cockiness cocksureness coefficient coerciveness coessential coffee coffeecake coffeehouse coffeepot coffer
    cofferdam coffin cognateness coheiress cohesiveness coiffured coiffures coiffuring coldness collarless collectedness
    collusiveness colonialness colorableness colorfulness colorless colossal colossi colossus coltishness combativeness
    comeliness comfortless comicalness commissar commissarial commissariat commissaries commissary commission
    commissional commissural commissure commonness compactness companionless compass compassionate completeness
    complexness composedness compositeness compossible compress compressedly compressible compressional compressively
    concaveness conceitedness concession concessional concessionary concessive conciseness concreteness concurrence
    concurrencies concurrency concurrent concurring concuss conduciveness conductress conferrable conferral conferrer
    confess confessant confessedly confessional confessionary confidingness confirmedness confusedness congenialness
    congress congressional congressman congresswoman congruousness conicalness conjugateness connateness connectedness
    connoisseur consciousness contentedness contentless contrabass contrabassist contrariness contriteness coolness
    copiousness coralberries coralberry cordialness corkiness corporealness corpulentness corrals correct correctible
    correctional correctitude correctively correctives correctnesses correlate correlational correlatively correlatives
    correlativity correspond correspondent corridor corrigenda corrigendum corrigibility corrigible corroborate
    corroboratory corrode corrodible corrosible corrosion corrosive corrugate corrupt corruptible corruptionist
    corruptively corruptnesses cosiness cosseted cosseting costiveness costless costliness coulisse counteroffer
    countess countless courteousness courtliness coverless covertness covetousness cowardliness cowberries cowberry
    coyness coziness cubicalness cuff cuirass cuirassier cuisse culpableness cumbrousness cunningness curableness
    curassow curativeness cureless curiousness curliness curragh currant currencies currency current curricle curricula
    curricular curriculum curried currier currieries curriery curries currish curry currycomb cursedness cursiveness
    cursoriness curtness curvedness cussed cussednesses cusses cussing customariness cuteness cutoff cycloparaffin
    cynicalness cypress daff daffodil daffy daftness daguerreotype daguerreotypy dailiness daintiness damnableness
    dampness dandruff dandruffy dangerousness dankness dapperness daringness darkness darlingness dastardliness dateless
    daughterless dauntless dazedness deaconess deadliness deadness deafness dearness deathless debauchedness
    debonairness debtless decaffeinate deceitfulness decentness deceptiveness decidedness deciduousness decisiveness
    declass declassified declassifies declassify decommission decompress decorousness decrepitness decurrent decussate
    deepness defectiveness defenseless defensiveness deferrable deferral deferred deferrer definiteness deftness
    defunctness degauss degradedness degressive dejectedness delicateness delicatessen deliciousness delightedness
    deliriousness delusiveness dementedness demigoddess demission demitasse demoness demureness demurrable demurrage
    demurral demurrers demurring denseness depravedness depress depressant depressible depressingly depressively
    depressives depthless derisiveness derrick derringer derry deservedness deservingness desirableness desirousness
    desolateness desperateness dessert dessertspoon destituteness destress desultoriness detachedness detailedness
    deterrence deterrent devilishness deviousness devotedness devoutness dewberries dewberry dewiness dexterousness
    diarrhea diarrheal diarrheic diarrhetic diatessaron dickcissel diff differ difference different differentia
    differential differentiate difficile difficult difficulties difficulty diffidence diffident diffract diffractively
    diffuse diffusenesses diffusibility diffusible diffusionism diffusionist diffusively diffusiveness diffusivities
    diffusivity digestiveness diglossia digress digressional digressively dilatedness dilatoriness diligentness
    diluteness dimensionless dimness dinginess dingleberries dingleberry directionless directness directress direfulness
    direness dirtiness disaffect disaffectedly disaffiliate disaffirm disarrange disarray disassemble disassemblies
    disassembly disassociate discreetness discreteness discuss discussant discussible disembarrass diskless dismalness
    dismiss dismissal dismissible disparateness dispassionate dispossess dispossessory disquietness dissatisfied
    dissatisfies dissatisfy dissect dissectible dissed dissemblance dissemble dissemblingly disseminate disseminule
    dissension dissent dissentient dissentingly dissepiment dissertation disservice disses dissever disseverance
    dissidence dissident dissimilar dissimilarities dissimilarity dissimilate dissimilatory dissimilitude dissimulate
    dissing dissipate dissipatedly dissociable dissociate dissolubility dissoluble dissolute dissolve dissolvent
    dissonance dissonant dissuade dissuasion dissuasive dissymmetric dissymmetries dissymmetry distaff distantness
    distinctness distortedness distress distressfully distressingly diverseness divineness divisibleness divisiveness
    dizziness doff dogberries dogberry doggedness doggishness dolefulness dolorousness doltishness donnishness doorless
    dossal dossier dotless dottiness doubleness doubtfulness doubtless doughiness doughtiness dourness dowdiness
    downrightness downwardness doziness dubiousness duchess duchesse ductless dueness duff duffel dullness dumbness
    dumpiness durableness duresses duskiness dustiness dustless duteousness dutifulness dwarfishness dwarfness dyestuff
    dysmenorrhea eagerness earless earliness earnestness earring earthiness earthliness earwitness easiness
    easygoingness echoless edelweiss edgeless edginess edibleness editress eelgrass eeriness effable efface effect
    effectible effective effectivity effectual effectuality effectuate effeminacies effeminacy effeminate effendi
    efferent effervesce effervescence effervescency effervescent effete effetenesses efficacies efficacious efficacy
    efficiencies efficiency efficient effigies effigy effloresce efflorescence efflorescent effluence effluent effluvia
    effluvial effluvium efflux effort effortlessly effronteries effrontery effulgence effulgent effuse effusively
    effusiveness eggless egregiousness egress elaborateness elatedness elderberries elderberry elderliness electiveness
    electress elfishness eloquentness elusiveness embarrass embarrassedly embassage embassies embassy emboss embossings
    emissaries emissary emission emissive emissivities emissivity emotionless emotiveness empress emptiness emulousness
    enchantress encompass endless endlessnesses enduringness engagingness engineless engross engrossedly engrossingly
    enjoyableness enormousness entireness enviableness enviousness ephemeralness equableness equerries equerry
    equitableness equivocalness erectness errancies errancy errand errant errantry errata erratic erratical erraticism
    erratum erred erring erroneous error errs eruditeness essay essayist essayistic essence essential essentialism
    essentialist essentiality estimableness eternalness etherealness ethicalness evasiveness evenness eventfulness
    eventless everydayness evilness exactingness exactness exaltedness excess excessively excessiveness excitableness
    exclusiveness excurrent excursiveness excusableness execrableness exemplariness exhaustless exiguousness exoticness
    expansiveness expensiveness expertness explicitness explosiveness express expressible expressibly expression
    expressional expressionism expressionist expressively expressivity expressman expressway exquisiteness extendedness
    extensiveness exterritorial extremeness eyedness eyeglass eyeless eyewitness ferry gaff gaffe gainfulness
    galactorrhea gallberries gallberry gameness gamesomeness gaminesses garishness garret garrison garrote garrulities
    garrulity garrulous gaseousness gassiness gassing gassy gaucheness gaudiness gauntness gauss gauziness gawkiness
    gayness gelidness genderless generalissimo generalness generousness genialness genteelness gentleness genuineness
    germaneness gerrymander gesso ghastliness ghostliness ghoulishness giantess gibbousness giddiness giftedness
    giganticness gingerliness gingerness giraffe girlishness givenness goalless goddess godless godlessnesses
    godlikeness godliness goldenness gonorrhea gonorrheal gonorrheic goodliness goodness goofiness gooseberries
    gooseberry gorgeousness goriness gossamer gossamery gossip gossipmonger gossipry gossipy gossypol goutiness
    governess guardedness guerrilla guess guessworks guff guffaw guilefulness guileless guiltiness guiltless gumminess
    gunless gushiness gusset gussied gussies gustiness gutless gutturalness gyrocompass habitableness habitualness
    hackberries hackberry haggardness haggishness hairdresser hairdressing hairiness hairless haleness halfness
    hammerless handbarrow handcuff handedness handiness handleless handsomeness haphazardness hapless haplessnesses
    happiness harass harassingly harborless hardiness hardness harmfulness harmless harness harridan harried harrier
    harries harrow harrowingly harry harshness hasenpfeffer hassium hassle hassock hastiness hatefulness hatless
    haughtiness hazardousness haziness headdress headiness headless headmistress healthfulness healthiness heartedness
    heartiness heartless heartsickness heatless heavenliness heaviness heedfulness heedless heelless heftiness
    heinousness heiress heirless hellishness helpfulness helpless hemorrhage hemorrhagic hemorrhoid hemorrhoidal
    hereticalness heroicalness herring herringbone hessite hiddenness hideousness highness hilariousness hilliness
    hingeless hippogriff hirsuteness hissed hisses hissing hitless hoariness hoarseness hoggishness holiness hollowness
    homeless homeliness homesickness homeyness honestness honorableness hoodedness hoodless hookedness hookless
    hopefulness hopeless horizonless hornedness horniness hornless horrendous horrent horrible horribly horrid horrific
    horrifically horrification horrified horrifies horrify horripilate horror horseless horsiness hostess hotheadedness
    hotness hourglass houseless housemistress huckleberries huckleberry huff huffier huffily huffiness huffish huffy
    hugeness humaneness humanness humbleness humorless humorousness humpless hungriness huntress hurrah hurricane
    hurried hurrier hurries hurry hurtfulness husbandless huskiness hussar hussies hussy hypercorrect hyssop iceless
    iciness idealess identicalness idleness idolatresses iffy ignobleness ignorantness illegibleness illiberalness
    illicitness illness illogicalness illusiveness illusoriness imageless imaginariness imitativeness immatureness
    immediateness immenseness imminentness immovableness immutableness impartialness impassability impassably impasse
    impassibilities impassibility impassible impassioned impassioning impassively impassiveness impassivities
    impassivity imperfectness imperiousness impermissible impetuousness impiousness impishness implicitness impoliteness
    impoliticness impossibilism impossibilist impossibilities impossibility impossible impossibly impress impressible
    impressibly impression impressional impressionism impressionist impressively improperness impuissance impuissant
    impulsiveness impureness inaccessible inaccessibly inactiveness inadmissible inadmissibly inanimateness inaptness
    incapableness incessancy incessant inchoateness incisiveness inclusiveness incorrect incorrigible incorrigibly
    incorrupt incorruptible incorruptibly incrassate incurableness incuriousness incurrence incurrent indebtedness
    indelibleness indifference indifferent indirectness indissociable indissoluble indissolubly inductiveness
    ineffabilities ineffability ineffable ineffably ineffaceable ineffaceably ineffective ineffectual inefficacies
    inefficacious inefficacy inefficiencies inefficiency inefficient ineptness inerrancies inerrancy inerrant inertness
    inessential inexactness inexpertness inexpressible inexpressibly inexpressive infamousness infectiveness inferrer
    infiniteness infirmness infusibleness ingeniousness ingenuousness ingress ingressives ingrownness inheritress
    inhumanness injuriousness inkberries inkberry inkiness innateness innerness innocuousness inoffensive insatiateness
    insecureness insensateness insidiousness insipidness insolubleness inspissate instantness instructress insufferable
    insufferably insufficiencies insufficiency insufficient insufflate insurrection intactness intendedness intenseness
    intensiveness intentness intercession intercessor intercessory interclass intercross intercurrent intermarriage
    intermarried intermarries intermarry intermission interoffice interosseous interracial interregional interregna
    interregnal interregnum interrelate interrogate interrogatories interrogatory interrupt interruptible intersession
    intimateness intrepidness intricateness introgression introgressive intromission intrusiveness intuitiveness
    intussuscept invalidness invectiveness inventiveness invidiousness inviolateness invisibleness inwardness
    irascibleness irksomeness ironicalness ironness irradiance irradiant irradiate irrational irrationalism
    irrationalist irrationalities irrationality irrationalize irreclaimable irreclaimably irrecoverable irrecoverably
    irrecusable irredeemable irredeemably irreducible irreducibly irreflexive irreformable irrefragable irrefragably
    irrefutable irrefutably irregardless irregular irregularities irregularity irrelative irrelevance irrelevancies
    irrelevancy irrelevant irreligion irreligious irremediable irremediably irremissible irremissibly irremovable
    irremovably irreparable irreparably irreplaceable irreplaceably irrepressible irrepressibly irresistible
    irresistibly irresolute irresolvable irrespective irrespirable irresponsible irresponsibly irresponsive
    irretrievable irretrievably irreverence irreverent irreverential irreversible irreversibly irrevocable irrevocably
    irrigable irrigate irrigational irritabilities irritability irritable irritably irritancy irritant irritate
    irritatedly irritatingly irrotational irrupt isinglass isogloss isoglossal issei issuance issuant issue itchiness
    kaffir kaffiyeh keelless keenness keyless kickoff kilogauss kindliness kindness kindredness kingless kingliness
    kinkiness kinless kiss kissability kissings kissy kittenishness kookaburra kumiss laboredness laboriousness laceless
    laciness lacrosse ladylikeness laggardness lameness lampless landless languidness lankiness lankness largeness
    largess larrikin larrup lasses lassie lassis lassitude lasso lastingness lateness laudableness laughableness
    lavishness lawfulness lawlessly lawlessness laxativeness laxnesses layoff laziness leadenness leaderless leadoff
    leafless leakiness leanness learnedness leatheriness lecherousness legginess legibleness legless leisureliness
    lengthiness lensless leopardess less lessee lesseeship lessen lesson letterpress leucorrhea levelness lewdness
    liableness liberalness licitness lidless lifeless lifelikeness lightless lightness lightsomeness likableness
    likeliness likeness liltingness limberness limbless limitedness limitless limpidness limpness lingonberries
    lingonberry lintless lioness lipless liquidness liquorishness lissom lissome listless literalness literariness
    litheness litigiousness littleness livableness liveliness liveness liverishness lividness livingness loaminess
    loathness loathsomeness lobeless localness lockless loess loessial loftiness loganberries loganberry logicalness
    logorrhea loneliness loneness lonesomeness longness looseness lopsidedness lordless lordliness lorries loss lostness
    loudness lousiness loutishness lovableness loveless loveliness lovelornness loverless lovesickness lovingness
    lowlinesses lowness lubberliness lucidness luckiness luckless lucrativeness ludicrousness luff lukewarmness
    luminousness lumpiness lumpishness lungless luridness lusciousness lushness lusterless lustfulness lustiness
    lustrousness luxuriousness lyricalness machineless madness maidenliness maimedness maladroitness maleness
    maliciousness malleableness maltiness manageress maneless manfulness manginess manifestness manifoldness manless
    manliness mannerless mannerliness mannishness mantissa manumission marchioness markedness marquess marred marriage
    married marries marrow marrowbones marry marshiness marvelousness masculineness mass massacre massage masse masseur
    masseuse massif massive massivenesses massy masterfulness masterless masterliness mastiff matchless mateless
    materialness matronliness mattress matureness mawkishness mayoress mazedness meagerness mealiness meaningless
    meanness measuredness measureless meatiness meatless mediateness mediterranean meekness meetness mellowness
    melodiousness memorableness memoryless menorrhagia menorrhea menorrhoea mercenariness mercifulness merciless
    mercurialness meritless merrily merriment merriness merry merrymaker merrymaking merrymeeting merrythought mess
    message messaline messenger messieurs messily messiness messmate messuage messy metrorrhagia microfossil midriff
    miff mightiness mildness militantness milkiness mindfulness mindless minuteness miriness mirror mirthfulness
    mirthless misaddress miscarriage miscarried miscarries miscarry misclassified misclassifies misclassify miscorrect
    miserableness miserliness misguidedness misimpression miss missal misshape misshapen missies missile missing mission
    missional missionaries missionary missis missish missives misspeak misspell misspellings misspend misstate misstep
    missy mistakenness mistiness mistress modeless moderateness modernness modishness moistness mojarra molasses
    moldiness momentariness momentousness moneyless monkishness monstrousness moodiness moonless morass morbidness
    moroseness morris morrow mortarless moss mossback mossiness mosslike mosstrooper mossy motherless motherliness
    motionless motiveless motiveness mournfulness mousiness mouthiness mouthless movableness moveless muchness muddiness
    muff muffet muffin muffle mugginess mulberries mulberry mulishness mundaneness murderess murderousness murkiness
    murrain murre murrelet muscleless mushiness muskiness muss mussel mussily mussiness mussy mustiness mutableness
    muteness mutinousness mycorrhizal myrrh mysticalness nailless naiveness nakedness nameless napless narcissi
    narcissism narcissist narcissistic narrate narrational narratively narratives narrow narrowingness narrowish
    narrownesses nastiness nationless nativeness nattiness naturalness naughtiness nauseousness navigableness nearness
    neatness nebulousness necessarian necessaries necessarily necessary necessitarian necessitate necessities
    necessitous necessity neckless needfulness neediness needless nefariousness negativeness neighborless neoclassic
    neoclassicism neoclassicist nerveless nerviness nervousness ness neutralness nevertheless newness newsiness newsless
    newsstand niceness niggardliness nightdress nightless nimbleness nippiness nobleness noblesse noiseless noisiness
    noisomeness nonaffiliated nonaggression nonaggressive nonassertive nonassignable nonbusiness nonclassical
    noncorroding noncorrosive noneffective nonessential nonetheless nonferrous nonirritant nonirritating nonoccurrence
    nonofficial nonrecurrent nonrecurring nonsuccess normativeness northernness noseless notableness notedness noteless
    nothingness notoriousness nowness noxiousness nudeness numberless numbness numerousness nuttiness oafishness oarless
    obdurateness obeseness objectiveness objectless oblateness obligingness obliqueness obliviousness oblongness
    obnoxiousness obsceneness obscureness obsess obsessional obsessives obsoleteness obstinateness obtrusiveness
    obtuseness obviousness occultness occurrence occurrent oddness odiousness odorless odorousness offal offbeat offcuts
    offed offend offendedly offense offensively offensiveness offensives offer offerings offertories offertory offhand
    offhandedly offhandedness office officeholder officer officership official officialdom officialese officialism
    officialize officiant officiate officinal officious offing offish offline offprint offs offscouring offset offshoot
    offshore offsider offspring ogress oiliness oilless oldness ominousness omissible omission omissive oneness
    onerousness onliness ooziness opaqueness openness operativeness opossum opportuneness oppositeness oppress
    oppressively orderless orderliness ordinariness ornateness orneriness orreries orrery orris orrisroot ossein osseous
    ossicle ossiferous ossific ossification ossified ossifies ossify ossuaries ossuarium ossuary otherness outclass
    outcross outgoingness outguess outness outrightness outspokenness outwardness ovalness overassess overcorrect
    overcurrent overdress overeagerness overissue overpass overpressure overrated overrates overrating overreach
    overrefined overrepresent override overripe overruff overrule overrun overrunning oversoftness overstaff
    overstressed overstuff overtness owlishness ownerless painfulness painless paintress palatableness palatialness
    paleness pallidness paltriness paperiness paraffin parentless parlousness parricidal parricide parried parries
    parrot parrotlet parrotlike parry parterre partialness partnerless pass passableness passably passage passageway
    passant passbook passementerie passenger passerine passibility passible passingly passings passion passional
    passionate passionflower passionlessly passivate passive passivenesses passivities passivity passkey passover
    passphrase passport passus password pastiness pastoralness patchiness pathless patisserie patness patroness
    patternless paunchiness payoff peaberries peaberry peaceableness peacefulness peachiness peakedness peakiness
    pearliness peeresses peerless peevishness pelisse pellucidness pendulousness penniless pennycress pensionless
    pensiveness penuriousness peppergrass pepperiness peppiness percuss percussionist percussively perfectness
    perfervidness perilousness perissodactyl perkiness permanentness permeableness permissible permissibly permission
    permissive pertness pertussis pervasiveness perverseness pervertedness perviousness peskiness pessaries pessary
    pessimal pessimism pessimist pessimistic petiteness pettiness photocurrent photoemission photoemissive physicalness
    piaffe pianissimo piassava pictorialness pierrot piffle piggishness pigheadedness pikestaff pilotless pinheadedness
    pinkness piousness pipeless pipless piquantness pissed pisses pissing piteousness pithiness pithless pitiableness
    pitifulness pitiless pocketless poetess poeticalness pointedness pointless poisonousness pokeberries pokeberry
    pokiness politeness politesse pompousness ponderousness pontiff poorness popishness popularness populousness
    porchless porousness porridge porridgy porringer portableness portionless portliness portress positiveness possess
    possessedly possessedness possession possessional possessively possessives possessory possibilities possibility
    possible possibly possum postclassic postclassical postmistress potableness potassic potassium potentness potpourri
    powerfulness powerless process profession progress publicness puckishness pudginess puerileness puff puffback
    puffball puffbird pufferies puffery puffily puffin puffiness puffy puissance puissant pulpiness pulseless punchless
    punctualness puniness punitiveness purblindness pureness purpleness purposeless purposiveness purr purringly
    pursiness pushfulness pusses pussies pussy pussycat pussyfoot putridness pyorrhea pyorrheal pyrrhic pyrrhotite
    pyrrole pyrrolidine pyrrolidone pythoness quaff quaintness qualmishness quarrel quarrelsome quarried quarrier
    quarries quarry quarryman quarterstaff queasiness queenliness queerness quenchless querulousness quickness quietness
    quiff quintessence quirkiness quizzicalness rabidness raciness radicalness raffia raffinate raffinose raffish
    raffishnesses raffle rafflesia ragamuffin raggedness railless raininess rainless rakishness rancidness rancorousness
    randomness ranginess rankness rapaciousness rapidness raptness rapturousness rareness rashness raspberries raspberry
    rationalness raucousness ravenousness rawness rayless reaccessed reactiveness readableness readdress readiness
    readmission reaffirm reaffirmation reafforest realness rearrange rearrest reasonless reassemble reassemblies
    reassembly reassert reassess reassign reassortment reassume reassumption reassurance reassure reassuringly rebuff
    recentness receptiveness recess recessional recessionary recessively recessiveness recessives reckless reclassified
    reclassifies reclassify reclusiveness recommission recompress reconditeness recorrect recross recurrence recurrent
    recurring reddishness rediscussed redissolve redness redress redressal reediness referral referrer reflexiveness
    regardless regress regressively regretfulness reissue relatedness relativeness relaxedness relentless reliableness
    religionless religiousness remarriage remarried remarries remarry remediless remiss remissibility remissible
    remissnesses remorseless remoteness removableness removedness renaissance reoccurrence reoffend repass repercussion
    repercussive repleteness repossess repress repressible repressionist repressively reprocess repulsiveness
    requisiteness rescission rescissory reservedness reshuffle resignedness resistiveness resistless resoluteness
    resourceless restaff restfulness restiveness restless resubmission resultless resurrect retentiveness retiredness
    retiringness retrocession retrogress rewardless ribless richness ricketiness riderless rifeness riff riffler riffles
    riffraff righteousness rightfulness rightness rigidness rigorousness rimless rindless ringless ringtoss riotousness
    ripeness riskiness riverless roadless robustness rockiness rockless roguishness roominess rootedness rootless
    ropiness rosiness ross rotisserie rottenness rotundness roughness roundedness roundness rowanberry rowdinesses
    rudderless ruddiness rudeness ruefulness ruff ruffian ruffianism ruffle rufflike ruggedness ruinousness ruleless
    rumness rungless runoff runtiness russet russety rustiness rustless ruthless ruttiness sacredness sadness safeness
    safflower saffron saffrony sagaciousness sageness saintliness salableness salaciousness sallowness salmonberries
    salmonberry salpiglossis saltinesses saltless saltness salutariness sameness sandglass sandiness saneness
    sanguineness sapless sappiness sargasso sargassum sarracenia sarrusophone sashless sass sassafras sassies sassy
    sateless sauceless saucerless sauciness savageness savoriness savorless scissors seaminess seamless seamstress
    seasickness seatless seaworthiness seborrhea seborrheic secession secessional secessionism secessionist secludedness
    seclusiveness secondariness secretiveness secureness sedateness sedentariness seditiousness seductiveness seductress
    sedulousness seediness seedless seemingness seemliness seeresses seldomness selectiveness selectness selfishness
    selfless selfness selfsameness semiclassical semidarkness semiofficial senseless sensibleness sensitiveness
    sensualness sensuousness separableness separateness sereneness seriousness serrate serried serviceberries
    serviceberry servileness sessile session sessional setoff settledness severeness sexless sickishness sickliness
    sickness sidedness sideless sierra sightless sightliness signless silentness silkiness silliness silverberries
    silverberry silveriness simpleness sincereness sinewless sinfulness singleness singularness sinisterness sinless
    sinuousness sirrah sissies sissified sissifies sissify sissiness sissy sissyish sisterliness sizableness soapberries
    soapberry soapiness soapless soberness sociableness soddenness soffit softness sogginess soilless solemnness
    soleness solidness solitariness solubleness solvableness somberness songfulness songstress sonless sonorousness
    soothingness sootiness soppiness sorceress sordidness soreness sorrel sorries sorrily sorriness sorrow sorrowfully
    sorrowfulness sorry soulfulness soulless soundless soundness sourceless sourness southernness suasiveness suaveness
    subassemblies subassembly subclass subjectless sublessee sublessor sublimeness submission submissive subterranean
    subterraneous subtileness subtleness success successful successional successively successorship succinctness
    succorless suddenness suffer sufferably sufferance sufferingly sufferings suffice sufficiencies sufficiency
    sufficient suffix suffixal suffixation suffocate suffocatingly suffragan suffrage suffragette suffragettism
    suffragism suffragist suffuse sugariness sugarless suitableness sulkiness sullenness sultriness summariness
    sumptuousness sunglass sunless sunniness superbness superclass superiorness supersession supineness supperless
    suppleness suppress suppressible supremeness sureness surliness surpass surpassingly surrealism surrealist
    surrealistic surrender surreptitious surreys surrogacies surrogacy surrogate surround surroundings susurrant
    susurrate susurrous susurrus swainishness swankiness swarthiness swartness sweatiness sweepingness sweetness
    swiftness swinishness swollenness symptomless systemless tacitness tackiness tactfulness tactless taffeta taffies
    taffrail taffy tailless taintless talentless talkativeness talkiness tallness tameless tameness tangibleness
    tankless tapeless tardiness tariff tarragon tarred tarried tarrier tarries tarriness tarry tartness taskmistress
    tassel tastefulness tasteless tastiness tautness tawdrinesses taxableness teaberry teachableness tearfulness
    tearless technicalness tediousness teemingness temperateness temperedness temporariness temptingness temptress
    tenableness tenaciousness tenantless tenderness tenseless tenseness tensionless tentativeness tenuousness tepidness
    terrace terrain terrane terrapin terraqueous terrarium terrazzo terrestrial terrible terribly terrier terries
    terrific terrifically terrified terrifies terrify terrifyingly terrine territorial territories territory terror
    terrorism terrorist terroristic terrorization terrorize terry terseness tessellate tessera tesseract tesseral
    testiness textureless thalassic thankfulness thankless themeless thickness thievishness thimbleberries thimbleberry
    thingness thinkableness thinness thirstiness thorniness thornless thoroughness thoughtless thumbless ticketless
    ticklishness tideless tidiness tiffanies tiffany tiffed tiffin tiffing tiffs tightness tigress timeless timelinesses
    timidness timorousness tininess tinniness tipsiness tipstaff tiredness tireless tiresomeness tissue tissuey
    toastmistress toeless toff toffee toffies toffy togetherness toilsomeness tolerableness tomboyishness tomorrow
    toneless tongueless toothless toothsomeness topless torrent torrential torrid torridities torridity torridnesses
    torsionless tortuousness toss tosspot tossup touchableness touchiness touchingness toughness towardliness
    traceableness traceless trackless tractableness traditionless traffic tragicness traitress tranquilness transferred
    transferrer transferring transgress transmissible transmission transmissive transship trashiness trebleness treeless
    tremulousness trespass tressed tresses tressing triableness trickiness trigness trimness triteness trivialness
    trousseau trousseaux trueness truffle trunkless truss trustfulness trustiness trustingness truthfulness truthiness
    tubbiness tubeless tuff tuffaceous tuffet tumidness tunableness tunefulness tuneless turbidness turgidness turnoff
    turret tussah tussle tussock tussocky tussore twitchiness typicalness ugliness ulcerousness ultimateness
    umbrellaless unaccessible unaddressed unadvisedness unaffected unaffiliated unaffordable unaggressive unanimousness
    unaptness unashamedness unassailable unassailably unassailed unassembled unasserted unassertive unassigned
    unassimilable unassimilated unassisted unassociated unassorted unassuageable unassuaged unassuming unassured
    unawareness unbarred unbendingness unbiasedness unblessed unboundedness unbrokenness unbuffered uncanniness
    unceasingness uncertainness unchasteness uncivilness unclassified uncleanliness uncleanness uncoloredness
    uncommonness uncompressed unconfessed uncorrect uncorrelated uncorrupt uncouthness uncross unctuousness
    undauntedness undecidedness undefinedness undercarriage underclass underclassman undercorrect undercurrent
    underdress underofficer underpass underrate underripe undersheriff understaff undeterred undifferenced undiscussed
    undissipated undissociated undissolved undress undutifulness unearthliness uneasiness unembarrassed unendingness
    unerring unessential unevenness unexpressed unexpressive unfailingness unfairness unfeelingness unfitness
    unfossilized unfoundedness unfunniness unfussy ungainliness ungodliness unguardedness unguessable unguessed
    unhandiness unhappiness unharness unhealthiness unholiness unhurried uniformness unimpassioned unimpressed
    unimpressive uninterrupted uniqueness unirrigated unissued universalness unjustness unkemptness unkindliness
    unkindness unknowingness unknownness unlawfulness unless unlikeliness unlikeness unlimitedness unloveliness
    unluckiness unmanliness unmarred unmarried unmindfulness unmissable unmuffle unmusicalness unnaturalness
    unnecessaries unnecessarily unnecessary unoffending unoffensive unofficial unpossessed unpressed unprocessed
    unprofessed unprogressive unquietness unreadiness unreassuring unrepressed unripeness unruffled unruliness
    unsafeness unsavoredness unsavoriness unseemliness unselfishness unsettledness unsightliness unsmilingness
    unsoundness unsparingness unspottedness unstableness unstaffed unsteadiness unstirred unstressed unstuffed
    unsuccessful unsuppressed unsurpassable unsurpassably unsurpassed untenableness unterrified unterrorized
    unthriftiness untidiness untimeliness untowardness untruss unusualness unvaryingness unwariness unwarrantable
    unwarrantably unwarranted unwashedness unweddedness unwelcomeness unwieldiness unwillingness unwitnessed
    unwittingness unwomanliness unwontedness unworldliness unworried unworthiness uppishness uprightness upwardness
    usableness usefulness useless uselessnesses usualness usuriousness uxoriousness vacantness vacationless vacuousness
    vagueness vainness valiantness validness valorousness valuableness valueless valveless vapidness vaporousness
    variableness variousness vasopressor vassal vassalage vastness veilless veinless venerableness vengefulness
    venialness venomousness venousness ventless venturousness veraciousness verbless verboseness verdurousness
    veritableness verruca versatileness verticalness vessel vexatiousness vibrationless vicariousness vichyssoise
    viciousness vicissitude viewless vigorless vigorousness vileness villainess virtuousness viscidness viscountess
    viscousness visibleness visionariness visionless vitalness vitreousness vivaciousness vividness vixenishness
    vocalness voiceless voidableness voidness volatileness volubleness voluntariness voraciousness voteless votiveness
    voussoirs vowelless vulgarness wackiness waffle waffly waggishness waistless waitress wakefulness wallless wannesses
    wantless wantonness wariness warmness warrant warrantably warrantee warrantied warranties warranty warred warren
    warrior washiness waspishnesses wassail wastefulness watchfulness wateriness waterless waveless waviness waxberries
    waxberry waxiness waywardness weakliness weakness wealthiness weaponless weariless weariness wearisomeness
    weatherglass weatherliness weediness weedless weightiness weightless weirdness welcomeness wellness wetness
    wheelbarrow wheelless wheeziness wherried wherries wherry wherryman whiff whiffle whiffletree whimsicalness
    whininess whippiness whiteness wholeness wholesomeness whorishness whortleberries whortleberry wickedness wideness
    wifeless wilderness wildness wiliness willfulness willingness windedness windiness windlass windless wineberries
    wineberry wineglass winglessness winningness winsomeness winterberries winterberry winterless wintriness wireless
    wiriness wiseness wishfulness wistfulness withdrawnness witless witlessnesses witness wittiness wobbliness
    woebegoneness woefulness wolfishness womanishness womanless womanliness wonderfulness wondrousness wontedness
    woodenness woodiness woodless woodruff wordiness wordless workableness workless worldliness worried worrier worries
    worriment worrisome worry worryingly worrywart worthiness worthless woundless wrasse wrathfulness wretchedness
    wrongfulness wrongness wryness yarrow yeastiness yellowishness yellowness yieldingness youngness youthfulness
    """)

    private static let suffixes = ["s", "es", "d", "ed", "ing", "ly", "er", "ers", "ment", "ments", "ion", "ions", "ness", "ful", "or", "ors", "able", "ive", "less"]

    private static func words(_ text: String) -> Set<String> {
        Set(text.split(whereSeparator: \.isWhitespace).map(String.init))
    }

    /// `word` viết thường; nhận cả dạng thêm hậu tố đơn giản (issues, assigned, passing).
    static func containsDoubled(_ word: String) -> Bool {
        if doubled.contains(word) { return true }
        for suffix in suffixes where word.hasSuffix(suffix) {
            let stem = String(word.dropLast(suffix.count))
            // `passs` là cố ý gõ để ra `pass`, không phải số nhiều của `pass`.
            if suffix == "s", stem.hasSuffix("s") { continue }
            if doubled.contains(stem) || (suffix != "s" && doubled.contains(stem + "e")) { return true }
        }
        return false
    }
}
