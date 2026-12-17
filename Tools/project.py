from pathlib import Path
import json
version=dict(l.strip().split('=',1) for l in Path('VERSION').read_text().splitlines() if '=' in l)
def uid(n):return f'{n:024X}'
objects={}
def obj(n,isa,**kwargs):
 objects[uid(n)]=dict(isa=isa,**kwargs)
 return uid(n)
sources=[];resources=[];files=[]
for i,f in enumerate(sorted(Path('App').glob('*.swift'))+[Path('Assets.xcassets')]+[x for x in sorted(Path('Data').iterdir()) if x.suffix!='.icns' and not x.name.startswith('.')]):
 kind='folder' if f.is_dir() and f.suffix!='.xcassets' else {'.swift':'sourcecode.swift','.xcassets':'folder.assetcatalog','.txt':'text','.json':'text.json'}.get(f.suffix,'file')
 files.append(obj(100+i,'PBXFileReference',lastKnownFileType=kind,path=str(f),sourceTree='<group>'))
 (sources if f.suffix=='.swift' else resources).append(obj(200+i,'PBXBuildFile',fileRef=files[-1]))
out=obj(3,'PBXFileReference',explicitFileType='wrapper.application',path='Habla.app',sourceTree='BUILT_PRODUCTS_DIR')
products=obj(4,'PBXGroup',children=[out],name='Products',sourceTree='<group>')
main=obj(5,'PBXGroup',children=files+[products],sourceTree='<group>')
phases=[obj(10+i,'PBX'+name+'BuildPhase',buildActionMask=2147483647,files=content,runOnlyForDeploymentPostprocessing=0) for i,(name,content) in enumerate([('Sources',sources),('Frameworks',[]),('Resources',resources)])]
proj=dict(SDKROOT='iphoneos',IPHONEOS_DEPLOYMENT_TARGET='26.0',CLANG_ENABLE_MODULES='YES',SWIFT_VERSION='5.0',ENABLE_USER_SCRIPT_SANDBOXING='YES')
app=dict(PRODUCT_NAME='Habla',PRODUCT_BUNDLE_IDENTIFIER='local.habla.dialog.personal',MARKETING_VERSION=version['HABLA_VERSION'],CURRENT_PROJECT_VERSION=version['HABLA_BUILD'],GENERATE_INFOPLIST_FILE='YES',INFOPLIST_KEY_NSMicrophoneUsageDescription='Для субтитров изучаемого языка. Звук не сохраняется.',INFOPLIST_KEY_NSSpeechRecognitionUsageDescription='Для распознавания речи на устройстве.',INFOPLIST_KEY_UILaunchScreen_Generation='YES',INFOPLIST_KEY_UIApplicationSceneManifest_Generation='YES',INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone='UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight',CODE_SIGN_STYLE='Automatic',TARGETED_DEVICE_FAMILY='1',SUPPORTED_PLATFORMS='iphoneos iphonesimulator',SUPPORTS_MACCATALYST='NO',SWIFT_OBJC_BRIDGING_HEADER='Vendor/ASR/include/tinyasr.h',ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon',ARCHS='arm64')
for sdk,suffix in [('iphoneos',''),('iphonesimulator','-sim')]:
 app[f'OTHER_LDFLAGS[sdk={sdk}*]']=['$(inherited)',f'$(SRCROOT)/Lib/aarch64-apple-ios{suffix}.a']
for i,options in enumerate([proj,app]):
 configs=[obj(20+2*i+k,'XCBuildConfiguration',name=name,buildSettings=dict(options,SWIFT_OPTIMIZATION_LEVEL=opt)) for k,(name,opt) in enumerate([('Debug','-Onone'),('Release','-O')])]
 obj(30+i,'XCConfigurationList',buildConfigurations=configs,defaultConfigurationIsVisible=0,defaultConfigurationName='Release')
target=obj(2,'PBXNativeTarget',name='Habla',productName='Habla',productType='com.apple.product-type.application',productReference=out,buildConfigurationList=uid(31),buildPhases=phases,buildRules=[],dependencies=[])
root=obj(1,'PBXProject',attributes=dict(BuildIndependentTargetsInParallel='YES'),mainGroup=main,productRefGroup=products,targets=[target],buildConfigurationList=uid(30),compatibilityVersion='Xcode 14.0',developmentRegion='ru',knownRegions=['ru','Base'],projectDirPath='',projectRoot='')
def encode(d,depth=0):
 sp='\t'*depth
 if isinstance(d,dict):return '{\n'+''.join(sp+'\t'+json.dumps(k)+' = '+encode(v,depth+1)+';\n' for k,v in d.items())+sp+'}'
 if isinstance(d,list):return '('+','.join(encode(x) for x in d)+')'
 return json.dumps(d,ensure_ascii=False)
path=Path('Habla.xcodeproj');path.mkdir(exist_ok=True)
(path/'project.pbxproj').write_text('// !$*UTF8*$!\n'+encode(dict(archiveVersion=1,classes={},objectVersion=56,objects=objects,rootObject=root))+'\n')
