"""Exports the trained weights into standalone Swift and Python runtimes."""
import ast, json, pathlib, base64, struct
from train_intents import ROOT,TRAIN,norm
m=json.loads((ROOT/'training'/'weights.json').read_text())
# Extract exact word-guard sets from source, then emit the same gates in both implementations.
tree=ast.parse((ROOT/'training'/'train_intents.py').read_text())
guard=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='guard')
sets={}
for n in ast.walk(guard):
    if isinstance(n,ast.Set) and all(isinstance(e,ast.Constant) and isinstance(e.value,str) for e in n.elts):
        sets[(n.lineno,n.col_offset)]=sorted({e.value for e in n.elts})
# Production guard intentionally more conservative than initial development evaluation.
deny=sets[min(sets)]
deny+=['без','необходимости','работает','работают','отправить','записывать','писать','переведи','слово','цитата','сказать','цитирует','времяпрепровождение','запомни','запомнить','длится','поездка','quote','quoted','about','расскажи-ка']
gates={}
for n in guard.body:
    if isinstance(n,ast.If) and isinstance(n.test,ast.Compare) and isinstance(n.test.left,ast.Name) and n.test.left.id=='k':
        k=n.test.comparators[0].value
        gates[k]=[sets[(x.lineno,x.col_offset)] for x in ast.walk(n) if isinstance(x,ast.Set)]
gates['help'][0]=sorted(set(gates['help'][0])-{'команд','команды','возможности','умения','вмієш'})
# Conservative vocabulary from training + generic courtesy words. Any unfamiliar
# payload/context must go through the ordinary conversational path, not ML auto-route.
generic=set('эй ну слушай пожалуйста будь добр джарвис jarvis скажи мне а сейчас еще можешь можно прошу давай так именно вообще мой моя мои моего моем у нас же то там на по вот really please kindly now just my me the a is are you can could tell show right проведи проведите сделай сделайте проверь проверьте покажи покажите назови назовите сообщи сообщите глянь посмотри подскажи підкажи кажи tell me more точно реальное нынешнее текущая текущее текущую текущий текущего сегодняшнее сегодняшнего сегодняшнюю нынешняя нынче сегодня сейчас тепер зараз сьогодні сегодняший ещё еще только просто именно реально немного разок сразу щас какой какого какие сколько какое что ж же ли уж'.split())
vocab={k:sorted(generic|{word for phrase in TRAIN[k] for word in norm(phrase).split()}) for k in gates}
weights=m['weights'];bias=m['bias']
PYHEAD='''# Generated synthetic intent model. No user data. Read-only categories only.
import math
LABELS = %r
WEIGHTS = %r
BIAS = %r
DENY = set(%r)
GATES = %r
VOCAB = %r
'''%(m['labels'],weights,bias,sorted(set(deny)),gates,vocab)
PYBODY='''
def predict(text):
    if len(text)>140 or any(c in text for c in '"“”«»\\n\\r'):return None
    n=' '.join(''.join(c if c.isalnum() else ' ' for c in text.lower().replace('ё','е')).split())
    words=set(n.split())
    if not words or len(words)>16 or words & DENY:return None
    t='^'+n+'$'; feats=set()
    for i in range(len(t)):
        for size in (2,3,4):
            if i+size>len(t):break
            h=2166136261
            for b in t[i:i+size].encode():h=((h^b)*16777619)&0xffffffff
            feats.add(h%1024)
    scores=[b+sum(row[i] for i in feats) for row,b in zip(WEIGHTS,BIAS)]
    order=sorted(range(len(scores)),key=scores.__getitem__);top=order[-1]
    k=LABELS[top];score=scores[top]
    if k=='other' or score-scores[order[-2]]<1.4 or 1/sum(math.exp(v-score) for v in scores)<.8:return None
    if not words.issubset(VOCAB[k]):return None
    if k=='help' and ('в' in words or 'in' in words):return None
    if k=='hello' and len(words)>6:return None
    if not all(words & set(g) for g in GATES[k]):return None
    return k
'''
(ROOT/'portable'/'fast_intent.py').write_text(PYHEAD+PYBODY)
j=lambda x:json.dumps(x,ensure_ascii=False,separators=(',',':'))
vocab_lines=',\n'.join(j(k)+': Set('+j(words)+')' for k,words in vocab.items())
gate_lines=',\n'.join(j(k)+': ['+','.join('Set('+j(g)+')' for g in gs)+']' for k,gs in gates.items())
SWHEAD='''import Foundation
// Generated synthetic intent model. No user data. Read-only categories only.
private let intentLabels = '''+j(m['labels'])+'''
private let intentWeights: [[Double]] = {
    let encoded = "'''+base64.b64encode(struct.pack('<'+'h'*(len(weights)*len(weights[0])),*[round(x*10000) for row in weights for x in row])).decode()+'''"
    guard let data=Data(base64Encoded:encoded),data.count==12288 else{return []}
    let bytes=[UInt8](data)
    return (0..<6).map { row in
        (0..<1024).map { col in
            let i=(row*1024+col)*2
            let bits=UInt16(bytes[i]) | (UInt16(bytes[i+1]) << 8)
            return Double(Int16(bitPattern:bits))/10000.0
        }
    }
}()
private let intentBias: [Double] = '''+j(bias)+'''
private let intentDeny = Set('''+j(sorted(set(deny)))+''')
private let intentVocabulary: [String:Set<String>] = [
'''+vocab_lines+'''
]
private let intentGates: [String:[Set<String>]] = [
'''+gate_lines+'''
]
'''
SWBODY=r'''
func fastIntent(_ input:String)->String? {
    guard input.count<=140,input.rangeOfCharacter(from:CharacterSet(charactersIn:"\"“”«»\n\r"))==nil else{return nil}
    let lowered=input.lowercased().replacingOccurrences(of:"ё",with:"е")
    let cleaned=String(String.UnicodeScalarView(lowered.unicodeScalars.map{CharacterSet.alphanumerics.contains($0) ? $0 : UnicodeScalar(32)!}))
    let words=Set(cleaned.split(whereSeparator:{$0.isWhitespace}).map(String.init))
    guard !words.isEmpty,words.count<=16,words.isDisjoint(with:intentDeny) else{return nil}
    let n=cleaned.split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
    let chars=Array(("^"+n+"$").unicodeScalars)
    var features=Set<Int>()
    for i in chars.indices {
        for size in [2,3,4] where i+size<=chars.count {
            var h:UInt32=2166136261
            for b in String(String.UnicodeScalarView(chars[i..<(i+size)])).utf8 {h=(h ^ UInt32(b)) &* 16777619}
            features.insert(Int(h % 1024))
        }
    }
    guard intentWeights.count==intentBias.count else{return nil}
    let scores=intentWeights.enumerated().map{index,row in intentBias[index]+features.reduce(0.0){$0+row[$1]}}
    let order=scores.indices.sorted{scores[$0]<scores[$1]}
    guard let top=order.last else{return nil}
    let k=intentLabels[top],score=scores[top]
    guard k != "other",score-scores[order[order.count-2]]>=1.4,1/scores.reduce(0.0,{$0+exp($1-score)})>=0.8,let gates=intentGates[k] else{return nil}
    guard let vocabulary=intentVocabulary[k],words.isSubset(of:vocabulary) else{return nil}
    if k=="help" && (!words.isDisjoint(with:["в","in"])){return nil}
    if k=="hello" && words.count>6{return nil}
    guard gates.allSatisfy({!words.isDisjoint(with:$0)}) else{return nil}
    return k
}
'''
(ROOT/'Source'/'FastIntent.swift').write_text(SWHEAD+SWBODY)
print('Exported runtimes',len(PYHEAD+PYBODY),len(SWHEAD+SWBODY))
