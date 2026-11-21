import Foundation

@main struct TelexMiniTests {
    static func main() {
        let vietnamese:[(String,String)] = [
            ("tieengs","tiếng"), ("vieetj","việt"), ("truowngf","trường"),
            ("nguowif","người"), ("toasn","toán"), ("ddawng","đăng"),
            ("caamr","cẩm"), ("duongdwf","đường"), ("khoer","khoẻ"),
            ("tieesng","tiếng"), ("uow","ươ"), ("esscape","escape"),
            ("chaof","chào"),("duwowngf","dường"),("hoaf","hoà"),
            ("thuys","thuý"),("quas","quá"),("quys","quý"),
            ("gias","giá"),("gif","gì"),("muoons","muốn"),
            ("tuyeenr","tuyển"),("nguyeenx","nguyễn"),
            ("huowsng","hướng"),("ruouwj","rượu"),
            ("khuyur","khuỷu"),("cuwus","cứu"),("yeeus","yếu"),
            ("quoocs","quốc"),("duongdwf","đường"),
            ("ddoojng","động"),("cawsn","cắn"),
            ("tuwj","tự"),("nhowx","nhỡ"),("vieecj","việc"),
            ("phowr","phở"),("phuws","phứ"),("trawsng","trắng"),
            ("chayj","chạy"),("chajy","chạy"),("chay","chay"),
            ("kieeur","kiểu"),("kieeru","kiểu"),
            ("nhieeuf","nhiều"),("nhieefu","nhiều"),
            ("vaayj","vậy"),("vaajy","vậy"),
            ("yeeus","yếu"),("yeesu","yếu"),
            ("nguowif","người"),("nguowfi","người"),
            ("muoons","muốn"),("muoosn","muốn"),
            ("tuyeenr","tuyển"),("tuyeern","tuyển"),
            ("vieecj","việc"),("vieejc","việc"),
            ("duongdwf","đường"),("duongdfw","đường"),
            ("ngoais","ngoái"),("ngoasi","ngoái"),
            ("tieengs","tiếng"),("tieesng","tiếng"),
            ("cha","cha")
        ]
        let english=["office","assets","testing","framework","plugin",
                     "password","dashboard","release","browser","github","script","hello",
                     "parameter","parameters","parameterized","parameterization",
                     "parametric","parametrize","params","parentheses","parallel","parser"]
        var failed=0, passed=0
        // Independent oracle: literal Unicode reference rows, not values
        // calculated by TelexComposer itself. The same TSV drives C# tests.
        let corpusPaths=[
            URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
                .appendingPathComponent("TelexMiniMac/Tests/telex-corpus.tsv"),
            URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Tests/telex-corpus.tsv")
        ]
        if let path=corpusPaths.first(where:{FileManager.default.fileExists(atPath:$0.path)}),
           let corpus=try? String(contentsOf:path,encoding:.utf8) {
            var checks=0
            for line in corpus.split(whereSeparator:\.isNewline) {
                if line.first=="#" || line.hasPrefix("raw\t") {continue}
                let cells=line.split(separator:"\t",omittingEmptySubsequences:false)
                guard cells.count==3 else {failed+=1;continue}
                let keys=String(cells[0]),expected=String(cells[1])
                let e=TelexComposer();e.smartEnglish=false
                e.useVni=String(cells[2])=="vni"
                for char in keys {_ = e.push(char)}
                if e.text==expected && e.finish()==expected {passed+=1}
                else {failed+=1;print("FAIL oracle \(keys) => \(e.text) / \(e.finish()), expected \(expected)")}
                checks+=1
            }
            print("Independent Telex/VNI Unicode oracle: \(checks) cases")
            if checks<4500 {failed+=1}
        } else {failed+=1;print("FAIL missing shared Telex oracle")}
        for (raw,want) in vietnamese {
            let e=TelexComposer();e.smartEnglish=true;e.restoreInvalid=true
            for c in raw { _=e.push(c) }
            if e.text==want { passed+=1 } else { failed+=1; print("FAIL Vietnamese: \(raw) => \(e.text), expected \(want)") }
        }
        for raw in english {
            let e=TelexComposer();e.smartEnglish=true;e.restoreInvalid=true
            var prefix=""
            for c in raw {
                prefix.append(c)
                let actual=e.push(c)
                // A repeated Telex key is an immediate escape. It may
                // temporarily omit the duplicate at "off"/"ass" until the
                // next key proves the user meant "office"/"assets".
                let overrides:[String:String]=[
                    "of":"ò","as":"á","tes":"té","test":"tét",
                    "das":"dá","off":"of","ass":"as"
                ]
                let expectedPrefix=overrides[prefix] ?? prefix
                if actual != expectedPrefix {
                    failed+=1
                    print("FAIL English in-progress: \(raw) at \(prefix) => \(actual), expected \(expectedPrefix)")
                } else { passed+=1 }
            }
            if e.text==raw && e.finish()==raw { passed+=1 }
            else { failed+=1; print("FAIL English: \(raw) => \(e.text) / \(e.finish())") }
        }
        // Unlisted English words test the algorithm, not the dictionary.
        // A temporary Telex interpretation is allowed only while a prefix
        // remains ambiguous; the fully typed unknown word must be literal.
        let unknownEnglish=[
            "paradoxical","paramagnets","privatization","fluctuation",
            "cryptanalysis","synchronization","customizable","cursorial",
            "verifiability","transactional","gradients","kernelization",
            "robustness","photorealistic","subroutines","whimsical",
            "microarchitecture","hyperparameterization","reparameterizing",
            "asynchronousness","combinatorialism","cryptomining",
            "dataclassification","encapsulationist","serializationist",
            "decentralizationist","typographically","unpredictability",
            "metaprogramming","cryptographically","infrastructural",
            "managerialism","keyboardless","firmwareless"
        ]
        for raw in unknownEnglish {
            if TelexComposer.english.contains(raw) {
                failed+=1; print("FAIL unlisted-word fixture is in dictionary: \(raw)")
                continue
            }
            let e=TelexComposer()
            for c in raw { _=e.push(c) }
            if e.text==raw && e.finish()==raw {passed+=1}
            else {failed+=1;print("FAIL unknown English: \(raw) => \(e.text) / \(e.finish())")}
        }
        // Shape key after a tone must be equivalent to shaping first.
        // The tone key may be interleaved between the original and
        // repeated vowel: xuo + s + o + ng -> xuống.
        let interleaved:[(String,String)]=[
            ("xuosong","xuống"),("xuoosng","xuống"),
            ("xuoongs","xuống"),("muosong","muống"),
            ("cuosong","cuống"),("xuofong","xuồng"),
            ("xuorong","xuổng"),("exe","exe"),("eex","ễ"),
            ("kieeru","kiểu"),("nhieefu","nhiều"),
            ("vaajy","vậy"),("book","book"),("good","good")
        ]
        for (raw,want) in interleaved {
            let e=TelexComposer()
            for c in raw {_ = e.push(c)}
            if e.text==want && e.finish()==want {passed+=1}
            else {failed+=1;print("FAIL interleaved tone and shape \(raw) => \(e.text)/\(e.finish()), expected \(want)")}
        }
        // The second shaping vowel may be typed after any tone mark.
        // Compare against the ordinary shape-first sequence across families.
        for stem in ["xuo","muo","cuo","kie","tua"] {
            guard let last=stem.last else {continue}
            for mark in "sfrxj" {
                let before=stem+String(mark)+String(last)+"ng"
                let after=stem+String(last)+String(mark)+"ng"
                let first=TelexComposer(),second=TelexComposer()
                for c in before {_ = first.push(c)}
                for c in after {_ = second.push(c)}
                let expected=second.finish()
                if first.text==expected && first.finish()==expected {
                    passed+=1
                } else {
                    failed+=1;print("FAIL interleaved shape/tone \(before) => \(first.text), expected \(expected)")
                }
            }
        }
        // Metamorphic coverage: for every tone key, moving it before the
        // final vowel of a legitimate diphthong must yield the same Unicode.
        // Covers 30 combinations beyond the manually curated word fixtures.
        for (stem,vowel) in [("kiee","u"),("nhiee","u"),
                             ("vaa","y"),("cha","y"),
                             ("nguow","i"),("yee","u")] {
            for tone in "sfrxj" {
                let before=stem+String(tone)+vowel
                let after=stem+vowel+String(tone)
                let first=TelexComposer(),second=TelexComposer()
                for c in before {_ = first.push(c)}
                for c in after {_ = second.push(c)}
                let wanted=second.finish()
                if first.text==wanted && first.finish()==wanted && wanted != before {
                    passed+=1
                } else {
                    failed+=1;print("FAIL tone placement \(before) => \(first.text), after \(after) => \(wanted)")
                }
            }
        }
        let snippetData="dc\tđược\nko\tkhông"
        if let rules=ProductivityCore.validateSnippets(snippetData) {
            for (raw,want) in [("dc","được"),("KO","không")] {
                if ProductivityCore.expand(raw,rules:rules,enabled:true)==want {passed+=1}
                else {failed+=1;print("FAIL macOS snippet \(raw)")}
            }
            if ProductivityCore.expand("dc",rules:rules,enabled:false)==nil {passed+=1}
            else {failed+=1}
        } else {failed+=1}
        if ProductivityCore.validateSnippets("@@\temail")==nil {passed+=1} else {failed+=1}
        if let macro=ProductivityCore.validateSnippets("today\t{date}"),
           let expanded=ProductivityCore.expand("today",rules:macro,enabled:true),
           expanded.count==10 && expanded.contains("-") {passed+=1}
        else {failed+=1}
        let extended="clip\t{clipboard}\ndatetime\t{datetime}\nmultiline\tline1\\nline2\ncursor\t{cursor}"
        if let macros=ProductivityCore.validateSnippets(extended) {
            var clipboardReads=0
            let value=ProductivityCore.expand("clip",rules:macros,enabled:true,
                clipboardProvider:{ clipboardReads += 1; return "a\nb\tc" })
            if value=="a b c" && clipboardReads==1 {passed+=1}
            else {failed+=1;print("FAIL clipboard on explicit trigger")}
            _=ProductivityCore.expand("datetime",rules:macros,enabled:true)
            if clipboardReads==1 {passed+=1}
            else {failed+=1;print("FAIL macro read clipboard without trigger")}
            if let timestamp=ProductivityCore.expand("datetime",rules:macros,enabled:true),
               timestamp.count==16 && timestamp.contains(" ") {passed+=1}
            else {failed+=1;print("FAIL datetime macro")}
            if ProductivityCore.expand("multiline",rules:macros,enabled:true)=="line1\nline2" {
                passed+=1
            } else {failed+=1;print("FAIL multiline snippet")}
            if ProductivityCore.expand("cursor",rules:macros,enabled:true)==nil {
                passed+=1
            } else {failed+=1;print("FAIL unsupported cursor marker")}
        } else {failed+=1;print("FAIL extended snippet validation")}
        if let profiles=ProductivityCore.validateProfiles("com.microsoft.vscode\tEnglish\ncom.google.Chrome\tBalanced") {
            if ProductivityCore.profile(for:"com.microsoft.vscode",rules:profiles)=="English" {passed+=1}
            else {failed+=1}
            if ProductivityCore.profile(for:"com.unknown.app",rules:profiles)=="Default" {passed+=1}
            else {failed+=1}
        } else {failed+=1}
        if ProductivityCore.symbols.contains("₫") {passed+=1}else {failed+=1}
        if SpellAdvisor.suggest("kiễu").contains("kiểu") {passed+=1}else {failed+=1}
        if SpellAdvisor.suggest("").isEmpty {passed+=1}else {failed+=1}
        // Simulated IMK marked-composition client: no live user input, and
        // each boundary commits the preceding marked syllable exactly once.
        for (input,expected) in [
            ("kieeru nhieefu vaajy","kiểu nhiều vậy"),
            ("xuosong chajy as","xuống chạy á"),
            ("ass exe eex","as exe ễ"),
            ("offfice parameter","office parameter"),
            ("boons beens","bốn bến"),
            ("nguowfi tuyeern","người tuyển")
        ] {
            let e=TelexComposer();var committed="";var marked=""
            for key in input {
                if key==" " {
                    committed+=e.finish()+" "; e.reset();marked=""
                } else {
                    marked=e.push(key)
                    if marked != e.text {failed+=1}
                }
            }
            committed+=e.finish()
            if committed==expected {passed+=1}
            else {failed+=1;print("FAIL mock IMK multiword \(input) => \(committed), expected \(expected)")}
        }
        // Accent keys must be applied immediately, even if an English word
        // such as "book" shares the same prefix. An exact English word can
        // recover later without delaying Vietnamese composition.
        let immediate:[(String,String)] = [
            ("as","á"),("ex","ẽ"),("exe","exe"),("ee","ê"),("eex","ễ"),
            ("ass","as"),("boosst","boost"),
            ("b","b"),("bo","bo"),("boo","bô"),("boon","bôn"),
            ("boons","bốn"),("aa","â"),("ee","ê"),("oo","ô"),
            ("tiee","tiê"),("tieen","tiên"),("tieengs","tiếng")
        ]
        for (raw,expected) in immediate {
            let e=TelexComposer()
            for c in raw { _=e.push(c) }
            if e.text==expected {passed+=1}
            else {failed+=1;print("FAIL instant Telex \(raw) => \(e.text), expected \(expected)")}
        }
        for (raw,expected) in [("book","book"),("books","books"),("good","good"),("boost","bốt")] {
            let e=TelexComposer()
            for c in raw { _=e.push(c) }
            if e.text==expected && e.finish()==expected {passed+=1}
            else {failed+=1;print("FAIL English after immediate shape: \(raw) => \(e.text) / \(e.finish())")}
        }
        // Regression for tone position: a raw vowel + tone + vowel must
        // not let the final vowel re-shape an already toned vowel.
        for (raw,expected) in [
            ("as","á"),("ass","as"),("ex","ẽ"),("exe","exe"),
            ("ee","ê"),("eex","ễ"),("as","á"),("exe","exe")
        ] {
            let e=TelexComposer()
            for c in raw { _=e.push(c) }
            if e.text==expected && e.finish()==expected {passed+=1}
            else {failed+=1;print("FAIL immediate tone and placement \(raw): \(e.text) / \(e.finish()), expected \(expected)")}
        }
        // Vietnamese mode wins when a complete Telex syllable conflicts
        // with a dictionary English word (been -> bên).
        for (raw,expected) in [
            ("bee","bê"),("been","bên"),("beens","bến"),
            ("teen","tên"),("seen","sên"),("boost","bốt")
        ] {
            let e=TelexComposer()
            for c in raw { _=e.push(c) }
            if e.text==expected && e.finish()==expected { passed+=1 }
            else { failed+=1;print("FAIL Vietnamese priority: \(raw) => \(e.text) / \(e.finish()), expected \(expected)") }
        }
        // UniKey-style repeat: a second copy of the most recent active
        // Telex key cancels the conversion and keeps the word literal.
        let escapes:[(String,String)] = [
            ("booss","boos"), ("boosst","boost"),("boosster","booster"),
            ("guitarr","guitar"),("ass","as"),("aaa","aa"),
            ("eee","ee"),("ooo","oo"),("ddd","dd"),
            ("aass","aas"),("uoww","uow"),
            ("boons","bốn"),("been","bên")
        ]
        for (raw,want) in escapes {
            let e=TelexComposer()
            for c in raw { _=e.push(c) }
            if e.text==want && e.finish()==want {passed+=1}
            else {failed+=1;print("FAIL Telex repeat escape \(raw) => \(e.text) / \(e.finish()), expected \(want)")}
        }
        do {
            let en=TelexComposer();en.preferEnglishExact=true
            for c in "been" {_ = en.push(c)}
            if en.text=="been" && en.finish()=="been" {passed+=1}
            else {failed+=1;print("FAIL English-first collision")}
            let vi=TelexComposer();vi.smartEnglish=false
            for c in "been" {_ = vi.push(c)}
            if vi.text=="bên" {passed+=1}
            else {failed+=1;print("FAIL Vietnamese-first collision")}
        }
        let vni:[(String,String)]=[
            ("bo6n1","bốn"),("tie6ng1","tiếng"),("da9ng8","đăng"),
            ("ma1","má"),("mo7","mơ"),("mu7","mư"),("uo7","ươ"),
            ("abc123","abc123")
        ]
        for (raw,want) in vni {
            let e=TelexComposer();e.useVni=true
            for c in raw { _=e.push(c) }
            if e.text==want && e.finish()==want {passed+=1}
            else {failed+=1; print("FAIL VNI \(raw) => \(e.text) / \(e.finish()), wanted \(want)")}
        }
        let e=TelexComposer();for c in "tieengs" { _=e.push(c) }
        e.backspace();_=e.push("g")
        if e.text=="tiếng" {passed+=1} else {failed+=1;print("FAIL backspace: \(e.text)")}
        // Deterministic stress: random words, editing and mode switches.
        // Keep only in-memory buffers; never record the user's text.
        var seed:UInt32=0x47A2B199
        for useVni in [false,true] {
            for _ in 0..<1500 {
                let e=TelexComposer();e.useVni=useVni
                let alphabet=Array(useVni ? "abcdefghijklmnopqrstuvxyz123456789" :
                                            "abcdefghijklmnopqrstuvxyz")
                var valid=true
                for _ in 0..<24 {
                    seed=seed &* 1664525 &+ 1013904223
                    let key=alphabet[Int(seed % UInt32(alphabet.count))]
                    _=e.push(key)
                    if e.text.count>e.raw.count {valid=false}
                    if seed & 31==0 {e.backspace()}
                }
                if e.finish().count>e.raw.count {valid=false}
                if valid {passed+=1} else {failed+=1;print("FAIL randomized composition invariant")}
            }
        }
        // Unmarked macOS IMK transport: committed edits replace only text
        // TelexMini inserted at the unchanged caret. No marked-text underline.
        let samples:[(String,String)] = [
            ("tieengs","tiếng"),("ddang","đang"),("chayj","chạy"),
            ("kieeru","kiểu"),("boons","bốn"),("nguowif","người")
        ]
        for (keys,expected) in samples {
            let composer=TelexComposer()
            var document="prefix "
            var rendered="",caret=(document as NSString).length
            var valid=true
            for char in keys {
                let existing=rendered
                let selection=NSRange(location:caret,length:0)
                let previous=existing.isEmpty ? nil : existing
                guard let replace=DirectCommitPlan.range(
                    rendered:existing,expectedCaret:existing.isEmpty ? nil : caret,
                    selection:selection,previousText:previous) else {
                    valid=false;break
                }
                _=composer.push(char)
                document=(document as NSString).replacingCharacters(in:replace,with:composer.text)
                rendered=composer.text
                caret=(document as NSString).length
            }
            if valid && composer.text==expected && document=="prefix "+expected {passed+=1}
            else {failed+=1;print("FAIL direct commit Telex \(keys)") }
        }
        let caret=NSRange(location:12,length:0)
        let rejection:[(NSRange,String?)] = [
            (NSRange(location:13,length:0),"tiếng"), // caret moved
            (caret,"wrong"),                           // text changed externally
            (NSRange(location:12,length:1),"tiếng"),  // user selected text
            (caret,nil)                               // cannot inspect document
        ]
        for (selection,visible) in rejection {
            if DirectCommitPlan.range(
                rendered:"tiếng",expectedCaret:12,selection:selection,
                previousText:visible)==nil {passed+=1}
            else {failed+=1;print("FAIL direct commit edit guard")}
        }
        let unicode=DirectCommitPlan.range(
            rendered:"😀",expectedCaret:7,
            selection:NSRange(location:7,length:0),previousText:"😀")
        if unicode==NSRange(location:5,length:2) {passed+=1}
        else {failed+=1;print("FAIL direct commit UTF16 range")}
        let normal=DirectCommitPlan.mutation(
            old:"ti",new:"tie",replacement:NSRange(location:5,length:2),
            selection:NSRange(location:7,length:0))
        if normal.range==NSRange(location:7,length:0) && normal.inserted=="e" {passed+=1}
        else {failed+=1;print("FAIL direct commit append-only input")}
        let transformed=DirectCommitPlan.mutation(
            old:"tie",new:"tiê",replacement:NSRange(location:5,length:3),
            selection:NSRange(location:8,length:0))
        if transformed.range==NSRange(location:5,length:3) && transformed.inserted=="tiê" {passed+=1}
        else {failed+=1;print("FAIL direct commit Telex replacement")}
        print("Passed \(passed), failed \(failed), vocabulary \(TelexComposer.english.count)")
        if failed != 0 { exit(1) }
    }
}
