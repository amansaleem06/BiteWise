// Local emulator only. No credentials, dependencies, or production writes.
// Start Firestore on 127.0.0.1:8189 with project demo-tastewise-tests and this repo's rules.
const assert = require('node:assert/strict');
const emulator = process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8189';
const base = 'http://' + emulator + '/v1/projects/demo-tastewise-tests/databases/(default)/documents';
const name = p => 'projects/demo-tastewise-tests/databases/(default)/documents/' + p;
const token = uid => [Buffer.from(JSON.stringify({ alg: 'none', typ: 'JWT' })).toString('base64url'),
  Buffer.from(JSON.stringify({ sub: uid, user_id: uid, email: uid+'@example.com', email_verified: true,
    aud: 'demo-tastewise-tests', iss: 'https://securetoken.google.com/demo-tastewise-tests',
    iat: Math.floor(Date.now()/1000), exp: Math.floor(Date.now()/1000)+3600,
    firebase: { sign_in_provider: 'password', identities: {} } })).toString('base64url'), ''].join('.');
const encode = v => v === null ? {nullValue:null} : typeof v === 'boolean' ? {booleanValue:v} :
  typeof v === 'number' ? {integerValue:String(v)} : typeof v === 'string' ? {stringValue:v} :
  Array.isArray(v) ? {arrayValue:{values:v.map(encode)}} : {mapValue:{fields:fields(v)}};
const fields = data => Object.fromEntries(Object.entries(data).map(([k,v])=>[k,encode(v)]));
const write = (path,data,timestamps=[]) => ({update:{name:name(path),fields:fields(data)},
  ...(timestamps.length ? {updateTransforms: timestamps.map(fieldPath=>({fieldPath,setToServerValue:'REQUEST_TIME'}))}: {})});
const patch = (path,data,timestamps=[]) => ({...write(path,data,timestamps),updateMask:{fieldPaths:Object.keys(data)}});
let passed = 0;
async function commit(uid,writes,allowed,label) {
  const r=await fetch(base+':commit',{method:'POST',headers:{'Authorization':'Bearer '+(uid==='owner'?'owner':token(uid)),'Content-Type':'application/json'},body:JSON.stringify({writes})});
  const body=await r.text();
  assert.equal(r.ok,allowed,label+': '+body);
  if(!allowed)assert.equal(r.status,403,label+': expected permission denied, not transport/rules compilation error');
  passed++;console.log('PASS '+label);
}
async function readDoc(uid,path,allowed,label) {
  const headers = uid ? {'Authorization':'Bearer '+(uid==='owner'?'owner':token(uid))} : {};
  const r=await fetch(base+'/'+path,{headers});
  const body=await r.text();
  assert.equal(r.ok,allowed,label+': '+body);
  if(!allowed)assert.ok(r.status===401||r.status===403,label+': expected unauthenticated or permission denied');
  passed++;console.log('PASS '+label);
  return r.ok ? JSON.parse(body) : null;
}
const profile = uid => ({email:uid+'@example.com',displayName:uid,displayNameLower:uid,photoUrl:null,role:'user',messagePrivacy:'everyone',emailVerified:true,followerCount:0,followingCount:0,postCount:0,phone:'legacy phone'});
const publicProfile = data => Object.fromEntries(Object.entries(data).filter(([key])=>[
  'displayName','displayNameLower','username','usernameLower','photoUrl','bio','role',
  'businessName','businessVerificationStatus','ownedRestaurantId','messagePrivacy',
  'followerCount','followingCount','postCount','suspended'
].includes(key)));
const profileWrites = uid => {
  const data=profile(uid);return [
    write('users/'+uid,data,['createdAt','updatedAt']),
    write('publicProfiles/'+uid,publicProfile(data),['createdAt','updatedAt'])
  ];
};
const post = uid => ({authorId:uid,restaurantId:'place',restaurantName:'Cafe',caption:'Lunch',media:[{url:'https://example.com/photo.jpg'}],likeCount:0,commentCount:0,shareCount:0,trendingScore:0});
async function main(){
  const reset=await fetch('http://' + emulator + '/emulator/v1/projects/demo-tastewise-tests/databases/(default)/documents',{method:'DELETE'});
  assert(reset.ok);
  await commit('alice',profileWrites('alice'),true,'new private and public profile can be created atomically');
  await commit('bob',profileWrites('bob'),true,'second private and public profile can be created atomically');
  await readDoc(null,'publicProfiles/alice',false,'anonymous users cannot read profiles');
  await readDoc('bob','users/alice',false,'another user cannot read private account data');
  const publicAlice=await readDoc('bob','publicProfiles/alice',true,'signed-in users can read public profile');
  assert.equal(publicAlice.fields.email,undefined);assert.equal(publicAlice.fields.phone,undefined);
  passed++;console.log('PASS public profile excludes email and legacy phone');
  await commit('alice',[patch('publicProfiles/alice',{email:'leak@example.com'})],false,'public profile schema rejects private fields');
  await commit('alice',[write('posts/pre-consent',post('alice'))],false,'publishing requires terms');
  await commit('alice',[patch('users/alice',{termsAcceptedVersion:'wrong'},['termsAcceptedAt'])],false,'wrong terms version rejected');
  for(const uid of ['alice','bob'])await commit(uid,[patch('users/'+uid,{termsAcceptedVersion:'2026-09-21'},['termsAcceptedAt'])],true,uid+' accepts terms');
  await commit('owner',[write('users/legacy',{email:'legacy@example.com',displayName:'Legacy',displayNameLower:'legacy',role:'user',emailVerified:true},['createdAt','updatedAt'])],true,'admin seeds incomplete legacy user');
  await commit('legacy',[patch('users/legacy',{termsAcceptedVersion:'2026-09-21'},['termsAcceptedAt'])],true,'legacy user accepts terms despite missing modern profile fields');
  await commit('owner',[write('chats/bob_legacy',{participants:['bob','legacy'],participantInfo:{bob:{name:'Bob'},legacy:{name:'Legacy'}}},['updatedAt'])],true,'admin seeds legacy conversation');
  await commit('owner',[
    write('users/bob/following/legacy',{}),
    write('users/legacy/following/bob',{})
  ],true,'legacy participants mutually follow');
  await commit('legacy',[
    write('chats/bob_legacy/messages/first',{senderId:'legacy',type:'text',text:'Hello'}),
    patch('chats/bob_legacy',{lastMessage:{text:'Hello',senderId:'legacy'}},['updatedAt'])
  ],true,'legacy user sends and updates existing conversation');
  await readDoc('bob','chats/bob_legacy/messages/first',true,'recipient can read persisted message');
  await commit('alice',[
    patch('users/alice',{bio:'Food lover\nCoffee enthusiast'},['updatedAt']),
    patch('publicProfiles/alice',{bio:'Food lover\nCoffee enthusiast'},['updatedAt'])
  ],true,'bio saves to private and public profiles atomically');
  await commit('alice',[patch('users/alice',{bio:'x'.repeat(161)})],false,'oversized bio denied');
  await commit('alice',[patch('users/alice',{role:'admin'})],false,'cannot self-grant moderation access');
  await commit('alice',[write('posts/alice-post',post('alice'))],true,'publishing works after terms');
  await commit('bob',[write('posts/bob-post',post('bob'))],true,'second author publishes');
  await commit('alice',[write('chats/alice_bob',{participants:['alice','bob']})],false,'stranger cannot create personal chat');
  await commit('alice',[write('users/alice/following/bob',{})],true,'one-way follow');
  await commit('alice',[write('chats/alice_bob',{participants:['alice','bob']})],false,'one-way follow cannot create personal chat');
  await commit('bob',[write('users/bob/following/alice',{})],true,'reciprocal follow');
  await commit('alice',[write('chats/alice_bob',{participants:['alice','bob']})],true,'mutual followers can create chat');
  const storyWrite=write('stories/personal',{
    authorId:'alice',authorName:'Alice',mediaUrl:'gs://bucket/stories/alice/photo.jpg',
    likeCount:0,commentCount:0
  },['createdAt']);
  storyWrite.update.fields.expiresAt={timestampValue:new Date(Date.now()+3600000).toISOString()};
  await commit('alice',[storyWrite],true,'owner creates personal story');
  await readDoc('alice','stories/personal',true,'owner can view own story');
  await readDoc('bob','stories/personal',true,'mutual follower can view story');
  await commit('owner',profileWrites('outsider'),true,'outsider fixture');
  await readDoc('outsider','stories/personal',false,'nonfriend cannot retrieve personal story directly');
  await commit('alice',[write('users/alice/blocked/bob',{},['createdAt'])],false,'partial block without reverse index denied');
  await commit('alice',[write('users/alice/blocked/bob',{},['createdAt']),write('users/bob/blockedBy/alice',{},['createdAt'])],true,'atomic bilateral block index allowed');
  await commit('bob',[write('users/bob/following/alice',{})],false,'blocked peer cannot follow');
  await commit('alice',[write('users/alice/following/bob',{})],false,'blocker cannot follow peer');
  await commit('bob',[write('posts/alice-post/likes/bob',{})],false,'blocked peer cannot like');
  await commit('bob',[write('posts/alice-post/comments/reply',{authorId:'bob',text:'hello'})],false,'blocked peer cannot comment');
  await commit('bob',[write('chats/alice_bob/messages/reply',{senderId:'bob',type:'text',text:'hello'})],false,'blocked peer cannot message existing chat');
  await commit('alice',[write('chats/alice_bob/messages/reply2',{senderId:'alice',type:'text',text:'hello'})],false,'blocker cannot message existing chat');
  await commit('bob',[write('users/alice/notifications/spam',{actorId:'bob',actorName:'Bob',type:'follow',read:false})],false,'blocked peer cannot send notification');
  await commit('bob',[{delete:name('users/alice/blocked/bob')}],false,'peer cannot remove someone else block');
  const report={reporterId:'alice',targetType:'post',targetId:'bob-post',targetUserId:'bob',reason:'Harassment',status:'open'};
  await commit('alice',[write('reports/alice-report',report,['createdAt'])],true,'report is persisted');
  await commit('bob',[write('reports/forged-report',report,['createdAt'])],false,'reporter cannot be forged');
  await commit('alice',[patch('reports/alice-report',{status:'dismissed'})],false,'reporter cannot resolve their report');
  await commit('alice',[{delete:name('users/alice/blocked/bob')},{delete:name('users/bob/blockedBy/alice')}],true,'atomic unblock allowed');
  await commit('bob',[write('chats/alice_bob/messages/unblocked',{senderId:'bob',type:'text',text:'hello again'})],true,'messaging resumes after unblock');
  await commit('bob',[{delete:name('users/bob/following/alice')}],true,'unfollow');
  await commit('bob',[write('chats/alice_bob/messages/no-longer-friends',{senderId:'bob',type:'text',text:'hello'})],false,'unfollow prevents new messages in existing chat');
  await readDoc('bob','chats/alice_bob/messages/unblocked',true,'unfollow preserves message history');
  await readDoc('bob','stories/personal',false,'unfollow revokes private story access');
  await commit('alice',[{delete:name('stories/personal')}],true,'owner deletes personal story');
  await commit('owner',[patch('users/bob',{suspended:true})],true,'admin fixture suspends account');
  await commit('bob',[write('posts/suspended',post('bob'))],false,'suspended account cannot publish with existing token');
  await commit('bob',[patch('users/bob',{suspended:false})],false,'suspension cannot be self-cleared');
  // Restaurant owner tools.
  const soon=new Date(Date.now()+86400000).toISOString();
  const withTime=(w,field,at)=>{w.update.fields[field]={timestampValue:at};return w;};
  const terms={termsAcceptedVersion:'2026-09-21'};
  const ownerData={...profile('chef'),...terms,role:'restaurantOwner',businessName:'Cafe',
    businessVerificationStatus:'verified',ownedRestaurantId:'cafe'};
  await commit('owner',[
    write('users/chef',ownerData,['createdAt','updatedAt']),
    write('publicProfiles/chef',publicProfile(ownerData),['createdAt','updatedAt']),
    write('restaurants/cafe',{name:'Cafe',ownerId:'chef',claimed:true}),
    write('restaurants/rival',{name:'Rival',ownerId:'someone',claimed:true}),
    write('users/diner',{...profile('diner'),...terms},['createdAt','updatedAt']),
    write('publicProfiles/diner',publicProfile(profile('diner')),['createdAt','updatedAt'])
  ],true,'restaurant fixtures');
  const cafePost=(uid,extra={})=>({...post(uid),restaurantId:'cafe',...extra});
  const booking=()=>withTime(write('reservations/table',{userId:'diner',userName:'Diner',restaurantId:'cafe',partySize:2,status:'pending',utcOffsetMinutes:60}),'dateTime',soon);
  await commit('diner',[booking()],true,'diner requests a table');
  await readDoc('chef','reservations/table',true,'owner can read their bookings');
  await readDoc('alice','reservations/table',false,'others cannot read a booking');
  await commit('diner',[patch('reservations/table',{status:'confirmed'},['updatedAt'])],false,'diner cannot confirm their own booking');
  await commit('chef',[patch('reservations/table',{status:'completed'},['updatedAt'])],false,'pending booking cannot skip to completed');
  await commit('chef',[patch('reservations/table',{status:'confirmed'},['updatedAt'])],true,'owner confirms a booking');
  await commit('diner',[patch('reservations/table',{status:'cancelled'},['updatedAt'])],true,'diner cancels a booking');
  await commit('chef',[patch('reservations/table',{status:'confirmed'},['updatedAt'])],false,'owner cannot revive a cancelled booking');
  await commit('diner',[write('posts/review',cafePost('diner',{rating:4}),['createdAt'])],true,'diner rates a restaurant');
  await commit('diner',[write('posts/stub-review',{...post('diner'),restaurantId:'not-listed',rating:4},['createdAt'])],true,'rating a place without a listing still works');
  await commit('chef',[write('posts/self-review',cafePost('chef',{rating:5}),['createdAt'])],false,'owner cannot rate their own restaurant');
  await commit('chef',[write('posts/page-review',cafePost('chef',{rating:5,asRestaurantId:'cafe'}),['createdAt'])],false,'restaurant page cannot rate itself');
  await commit('chef',[write('posts/plain',cafePost('chef'),['createdAt'])],true,'owner on an older app version can still post');
  await commit('chef',[patch('posts/plain',{rating:5})],false,'owner cannot add a rating afterwards');
  await commit('chef',[write('posts/rival-review',{...post('chef'),restaurantId:'rival',rating:3},['createdAt'])],true,'owner can rate another restaurant');
  await commit('chef',[withTime(write('posts/offer',cafePost('chef',{asRestaurantId:'cafe',pageKind:'promo'}),['createdAt']),'expiresAt',soon)],true,'owner publishes an offer with an end date');
  await commit('diner',[write('posts/fake-page',cafePost('diner',{asRestaurantId:'cafe'}),['createdAt'])],false,'diner cannot post as a restaurant');
  const reply={response:'Thank you'};
  await commit('chef',[write('restaurants/cafe/reviewResponses/review',reply,['updatedAt'])],true,'owner replies to a review');
  await readDoc('alice','restaurants/cafe/reviewResponses/review',true,'signed-in users read review replies');
  await commit('diner',[write('restaurants/cafe/reviewResponses/review',reply,['updatedAt'])],false,'diner cannot reply as the restaurant');
  await commit('chef',[write('restaurants/rival/reviewResponses/rival-review',reply,['updatedAt'])],false,'owner cannot reply for another restaurant');
  await commit('diner',[write('chats/chef_diner',{participants:['chef','diner']})],true,'diner can message a verified restaurant');
  const r=await fetch(base+'/users/alice',{headers:{Authorization:'Bearer owner'}});const data=await r.json();
  assert.equal(data.fields.phone.stringValue,'legacy phone');passed++;console.log('PASS existing phone preserved');
  console.log('All '+passed+' Firestore emulator checks passed.');
}
main().catch(e=>{console.error(e);process.exitCode=1;});
