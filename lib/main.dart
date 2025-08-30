
// ================== CONFIG ==================

// ============================================
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mime/mime.dart' as mime;
import 'package:flutter/foundation.dart' show kIsWeb;

// ================== CONFIG ==================

const supabaseUrl = 'https://rdaqokfnkwurckzozzos.supabase.co';
const supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJkYXFva2Zua3d1cmNrem96em9zIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTY0NDY1NjksImV4cCI6MjA3MjAyMjU2OX0.tRmH8UtS1QSqTL9xjDb3kMiaMwPEA2vkadSbZ-9dBdY';


final supa = Supabase.instance.client;
final ValueNotifier<ThemeMode> _themeMode = ValueNotifier(ThemeMode.light);

String _guessContentType(String filename, [Uint8List? bytes]) =>
    mime.lookupMimeType(filename, headerBytes: bytes) ?? 'application/octet-stream';

void _checkConfig() {
  assert(
    supabaseUrl.startsWith('https://') &&
        supabaseUrl.contains('.supabase.co') &&
        !supabaseUrl.endsWith('/') &&
        !supabaseUrl.contains('/rest') &&
        !supabaseUrl.contains('/auth'),
    'Invalid supabaseUrl',
  );
  assert(supabaseAnonKey.isNotEmpty, 'Paste anon key');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _checkConfig();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  runApp(const _RootApp());
}

class _RootApp extends StatelessWidget {
  const _RootApp({super.key});
  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1E9460);
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _themeMode,
      builder: (_, mode, __) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'SubSwap — KIIT',
        themeMode: mode,
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: seed, brightness: Brightness.light),
        darkTheme: ThemeData(useMaterial3: true, colorSchemeSeed: seed, brightness: Brightness.dark),
        home: const RootGate(),
      ),
    );
  }
}

class RootGate extends StatelessWidget {
  const RootGate({super.key});
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supa.auth.onAuthStateChange,
      builder: (_, __) => supa.auth.currentSession == null ? const LoginScreen() : const HomeScreen(),
    );
  }
}

// ================= LOGIN =================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}
class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  late final TabController _tabs;
  bool _busy = false;
  String? _msg, _err;

  static const _logoUrl =
      'https://upload.wikimedia.org/wikipedia/commons/thumb/8/8a/KIIT_University_Logo.svg/512px-KIIT_University_Logo.svg.png';

  bool _isKiit(String e) => e.trim().toLowerCase().endsWith('@kiit.ac.in');

  @override
  void initState() { super.initState(); _tabs = TabController(length: 2, vsync: this); }
  @override
  void dispose() { _tabs.dispose(); _email.dispose(); _pass.dispose(); _pass2.dispose(); super.dispose(); }

  String _prettyErr(Object e) {
    final s = e.toString();
    if (s.contains('404')) return 'Auth 404: Supabase URL is wrong.';
    if (s.contains('email_not_confirmed')) return 'Email not confirmed (check Auth settings).';
    if (s.contains('INSUFFICIENT_CREDITS')) return 'Owner needs ≥10 credits to accept this request.';
    return s;
  }

  Future<void> _ensureProfile() async {
    final u = supa.auth.currentUser!;
    final email = (u.email ?? '').toLowerCase();
    if (!email.endsWith('@kiit.ac.in')) {
      await supa.auth.signOut();
      throw 'Please sign in with your @kiit.ac.in account.';
    }
    final meta = u.userMetadata ?? {};
    final guessName = (meta['name'] ?? meta['full_name'] ?? meta['given_name'] ?? '').toString();
    final displayName = guessName.isNotEmpty ? guessName : (u.email?.split('@').first ?? '');
    await supa.from('profiles').upsert({
      'id': u.id,
      'email': u.email,
      'display_name': displayName,
    });
  }

  Future<void> _signIn() async {
    setState(() { _busy = true; _err = _msg = null; });
    try {
      final email = _email.text.trim(), pass = _pass.text.trim();
      if (!_isKiit(email)) throw 'Use your @kiit.ac.in email.';
      await supa.auth.signInWithPassword(email: email, password: pass);
      await _ensureProfile();
    } catch (e) { _err = _prettyErr(e); } finally { if (mounted) setState(() { _busy = false; }); }
  }

  Future<void> _signInWithGoogle() async {
    setState(() { _busy = true; _err = _msg = null; });
    try {
      await supa.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb
            ? '${Uri.base.scheme}://${Uri.base.host}${Uri.base.hasPort ? ':${Uri.base.port}' : ''}'
            : null,
        queryParams: {'hd': 'kiit.ac.in'},
      );
    } catch (e) {
      _err = _prettyErr(e);
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  void _openChangePassword() => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChangePassword()));

  @override
  Widget build(BuildContext context) {
    final seed = Theme.of(context).colorScheme.primary;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            elevation: 8, margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Image.network(_logoUrl, height: 72, errorBuilder: (_, __, ___) => Text('KIIT', style: TextStyle(fontSize: 36, color: seed))),
                const SizedBox(height: 8),
                Text('SubSwap — KIIT', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TabBar(controller: _tabs, labelColor: seed, tabs: const [Tab(text: 'Sign In'), Tab(text: 'Create Account')]),
                const SizedBox(height: 12),
                if (_err != null) Text(_err!, style: const TextStyle(color: Colors.red)),
                if (_msg != null) Text(_msg!, style: const TextStyle(color: Colors.green)),
                SizedBox(
                  height: 280,
                  child: TabBarView(controller: _tabs, children: [
                    Column(children: [
                      TextField(controller: _email, decoration: const InputDecoration(labelText: 'Email (@kiit.ac.in)', border: OutlineInputBorder())),
                      const SizedBox(height: 10),
                      TextField(controller: _pass, decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()), obscureText: true),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: FilledButton.icon(
                          onPressed: _busy ? null : _signIn,
                          icon: _busy ? const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.login),
                          label: const Text('Sign In'),
                        )),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(onPressed: _openChangePassword, icon: const Icon(Icons.password), label: const Text('Change Password')),
                      ]),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _signInWithGoogle,
                          icon: const Icon(Icons.g_mobiledata),
                          label: const Text('Continue with Google'),
                        ),
                      ),
                    ]),
                    Column(children: [
                      TextField(controller: _email, decoration: const InputDecoration(labelText: 'Email (@kiit.ac.in)', border: OutlineInputBorder())),
                      const SizedBox(height: 10),
                      TextField(controller: _pass, decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()), obscureText: true),
                      const SizedBox(height: 10),
                      TextField(controller: _pass2, decoration: const InputDecoration(labelText: 'Confirm Password', border: OutlineInputBorder()), obscureText: true),
                      const SizedBox(height: 12),
                      SizedBox(width: double.infinity, child: FilledButton.icon(
                        onPressed: _busy ? null : () async {
                          setState(() { _busy = true; _err = _msg = null; });
                          try {
                            final email = _email.text.trim(), pass = _pass.text.trim(), pass2 = _pass2.text.trim();
                            if (!_isKiit(email)) throw 'Use your @kiit.ac.in email.';
                            if (pass.length < 6) throw 'Password must be at least 6 characters.';
                            if (pass != pass2) throw 'Passwords do not match.';
                            await supa.auth.signUp(email: email, password: pass);
                            await supa.auth.signOut();
                            _msg = 'Account created. Please sign in.';
                            _tabs.index = 0;
                          } catch (e) { _err = _prettyErr(e); } finally { if (mounted) setState(() { _busy = false; }); }
                        },
                        icon: _busy ? const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.person_add),
                        label: const Text('Create Account'),
                      )),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// --------------- CHANGE PASSWORD ---------------
class ChangePassword extends StatefulWidget { const ChangePassword({super.key}); @override State<ChangePassword> createState()=>_ChangePasswordState(); }
class _ChangePasswordState extends State<ChangePassword>{
  final _new=TextEditingController(); bool _busy=false; String? _err,_ok;
  @override void dispose(){_new.dispose();super.dispose();}
  Future<void>_update()async{setState(()=>_busy=true);try{await supa.auth.updateUser(UserAttributes(password:_new.text.trim()));_ok='Password updated.';}catch(e){_err=e.toString();}finally{setState(()=>_busy=false);}}
  @override Widget build(BuildContext c){return Scaffold(appBar:AppBar(title:const Text('Change Password')),body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:420),child:Card(margin:const EdgeInsets.all(16),child:Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[if(_err!=null)Text(_err!,style:const TextStyle(color:Colors.red)),if(_ok!=null)Text(_ok!,style:const TextStyle(color:Colors.green)),TextField(controller:_new,obscureText:true,decoration:const InputDecoration(labelText:'New password',border:OutlineInputBorder())),const SizedBox(height:12),SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:_busy?null:_update,icon:const Icon(Icons.save),label:Text(_busy?'Please wait…':'Update')))],))))));}
}

// ================= HOME =================
class HomeScreen extends StatefulWidget { const HomeScreen({super.key}); @override State<HomeScreen> createState()=>_HomeScreenState(); }
class _HomeScreenState extends State<HomeScreen>{
  String _dept=''; List<String> _subjects=[]; int _credits=0;
  Set<String> _helpers = {}; // users who helped me before

  @override void initState(){
    super.initState();
    _enforceKiitDomain();
    _loadProfile();
    _loadHelpers();
  }

  Future<void> _enforceKiitDomain() async {
    final email = supa.auth.currentUser?.email ?? '';
    if (!email.toLowerCase().endsWith('@kiit.ac.in')) {
      await supa.auth.signOut();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in with your @kiit.ac.in Google account.')),
      );
    }
  }

  Future<void>_loadProfile()async{
    final u=supa.auth.currentUser!;
    final p=await supa.from('profiles').select().eq('id',u.id).maybeSingle();
    if(p!=null){
      setState(() {
        _dept=(p['dept']??'') as String;
        _credits=(p['credits']??0) as int;
        final raw=(p['subjects']??'') as String? ?? '';
        _subjects=raw.split(',').map((e)=>e.trim()).where((e)=>e.isNotEmpty).toList();
      });
    }
  }

  Future<void> _loadHelpers() async {
    final me = supa.auth.currentUser!.id;
    final rows = await supa.from('requests')
      .select('accepted_by')
      .eq('owner', me)
      .inFilter('status', ['accepted', 'completed']);
    setState(() {
      _helpers = rows.map((r) => r['accepted_by'] as String?).where((v) => v != null).cast<String>().toSet();
    });
  }

  Future<void>_openProfile()async{
    final saved=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>const ProfileScreen()));
    if(saved==true){await _loadProfile();}
  }

  bool _overlap(String aStart,String aEnd,String bStart,String bEnd){
    int m(String t){final p=t.split(':');return int.parse(p[0])*60+int.parse(p[1]);}
    final a1=m(aStart), a2=m(aEnd), b1=m(bStart), b2=m(bEnd);
    return a1<b2 && b1<a2;
  }

  Future<void> _accept(Map<String,dynamic> d) async {
    final me=supa.auth.currentUser!;
    try{
      if(d['owner']==me.id){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('You cannot accept your own request.')));return;}
      final sameDay=await supa.from('requests').select('slot_start,slot_end').eq('accepted_by',me.id).eq('status','accepted').eq('date',d['date'] as String);
      final hasConflict=sameDay.any((r)=>_overlap(d['slot_start'],d['slot_end'],r['slot_start'],r['slot_end']));
      if(hasConflict){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Time conflict with another accepted class.')));return;}

      final prof = await supa.from('profiles').select('display_name,email').eq('id', me.id).maybeSingle();
      final acceptName = (prof?['display_name'] ?? '') as String? ?? '';
      final acceptEmail = (prof?['email'] ?? '') as String? ?? me.email ?? '';

      final res=await supa.from('requests')
          .update({'status':'accepted','accepted_by':me.id,'accepted_by_name':acceptName,'accepted_by_email':acceptEmail})
          .eq('id',d['id']).select();
      if(res.isEmpty) throw 'Update failed.';
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Accepted. (Owner debited 10 credits)')));
    }catch(e){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }

  Future<void> _reopen(String id) async {
    await supa.from('requests').update({'status':'open','accepted_by': null, 'accepted_by_name': null, 'accepted_by_email': null}).eq('id',id);
    await _loadProfile();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Request reopened. (Credits refunded if applicable)')));
  }

  Future<void> _cancel(String id) async {
    try{
      await supa.from('requests').update({'status':'cancelled'}).eq('id',id);
      if(mounted){
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Request cancelled.')));
        setState((){}); // list will rebuild and hide cancelled
      }
    }catch(e){
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _complete(String id) async {
    try{
      await supa.from('requests').update({'status':'completed'}).eq('id',id);
      await _loadProfile();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Marked completed. (Acceptor +10 credits)')));
    }catch(e){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }

  Future<Uri?> _signedUrl(String bucket, String? path) async {
    if(path==null||path.isEmpty) return null;
    final r=await supa.storage.from(bucket).createSignedUrl(path, 60);
    return Uri.tryParse(r);
  }

  @override
  Widget build(BuildContext context){
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('SubSwap — Requests'),
          actions: [
            Center(child: Padding(
              padding: const EdgeInsets.only(right:10),
              child: Chip(label: Text('Credits: $_credits')),
            )),
            ValueListenableBuilder(
              valueListenable: _themeMode,
              builder: (_, ThemeMode mode, __) => IconButton(
                tooltip: mode==ThemeMode.dark? 'Light mode' : 'Dark mode',
                onPressed: () => _themeMode.value = mode==ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
                icon: Icon(mode==ThemeMode.dark ? Icons.light_mode : Icons.dark_mode),
              ),
            ),
            IconButton(onPressed:_openProfile, icon: const Icon(Icons.person)),
            IconButton(onPressed:()=>supa.auth.signOut(), icon: const Icon(Icons.logout)),
          ],
          bottom: const TabBar(tabs:[Tab(text:'Open'),Tab(text:'My Requests'),Tab(text:'Accepted by me')]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed:() async {
            final posted=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>const CreateRequest()));
            if(posted==true){ setState((){}); }
          },
          icon: const Icon(Icons.add), label: const Text('New Request')
        ),
        body: TabBarView(children:[
          // ========== OPEN (visible to others; no past filter now) ==========
          StreamBuilder<List<Map<String,dynamic>>>(
            stream: supa.from('requests').stream(primaryKey:['id']).map((rows){
              final me=supa.auth.currentUser!.id;
              final list=rows.where((r){
                final status=(r['status']??'')=='open';
                final notMine=r['owner']!=me;
                return status && notMine;
              }).toList()
                ..sort((a,b)=>(b['created_at'] as String).compareTo(a['created_at'] as String));
              return list;
            }),
            builder:(_,snap){
              if(!snap.hasData) return const Center(child:CircularProgressIndicator());
              final docs=snap.data!;
              if(docs.isEmpty) return const Center(child:Text('No open requests.'));
              return ListView.separated(
                padding:const EdgeInsets.all(12),
                itemCount:docs.length, separatorBuilder:(_, __)=>const SizedBox(height:8),
                itemBuilder:(_,i){
                  final d=docs[i];
                  final helpedYou = _helpers.contains(d['owner']);
                  return Card(
                    child: ListTile(
                      leading: _OwnerAvatar(ownerId: d['owner'] as String?),
                      title: Row(children:[
                        Expanded(child: Text('${d['subject']??''}  •  ${d['section']??''}')),
                        if(d['is_urgent']==true) const Padding(padding:EdgeInsets.only(left:6), child: Chip(label: Text('URGENT'), backgroundColor: Colors.redAccent)),
                        if(helpedYou) const Padding(padding:EdgeInsets.only(left:6), child: Chip(label: Text('Helped you before'))),
                      ]),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start,children:[
                        Text('${d['date']??''}  ${d['slot_start']??''}-${d['slot_end']??''}  •  Room ${d['room']??''}'),
                        Text('By: ${(d['owner_name']??'') as String}  (${(d['owner_email']??'') as String})'),
                        if((d['activity_file_path']??'').toString().isNotEmpty)
                          FutureBuilder<Uri?>(
                            future:_signedUrl('classfiles', d['activity_file_path']),
                            builder:(_,s)=> s.hasData
                              ? TextButton.icon(onPressed:()=>launchUrl(s.data!), icon:const Icon(Icons.attach_file), label: const Text('Open activity file'))
                              : const SizedBox.shrink(),
                          ),
                        if((d['activity_drive_url']??'').toString().isNotEmpty)
                          TextButton.icon(onPressed:()=>launchUrl(Uri.parse(d['activity_drive_url'])), icon:const Icon(Icons.cloud), label: const Text('Open activity (Drive)')),
                      ]),
                      isThreeLine: true,
                      trailing: FilledButton(onPressed: ()=>_accept(d), child: const Text('Accept')),
                    ),
                  );
                },
              );
            },
          ),

          // ========== MY REQUESTS (hide cancelled) ==========
          StreamBuilder<List<Map<String,dynamic>>>(
            stream: supa.from('requests').stream(primaryKey:['id']).map((rows){
              final me=supa.auth.currentUser!.id;
              final list=rows.where((r)=>r['owner']==me && (r['status'] ?? '') != 'cancelled').toList()
                ..sort((a,b)=>(b['created_at'] as String).compareTo(a['created_at'] as String));
              return list;
            }),
            builder:(_,snap){
              if(!snap.hasData) return const Center(child:CircularProgressIndicator());
              final docs=snap.data!;
              if(docs.isEmpty) return const Center(child:Text('You have not created any requests.'));
              return ListView.separated(
                padding:const EdgeInsets.all(12),
                itemCount:docs.length, separatorBuilder:(_, __)=>const SizedBox(height:8),
                itemBuilder:(_,i){
                  final d=docs[i];
                  final status=d['status'] as String? ?? 'open';
                  return Card(
                    child: ListTile(
                      leading: _OwnerAvatar(ownerId: d['owner'] as String?),
                      title: Text('${d['subject']??''}  •  ${d['section']??''}'),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start,children:[
                        Text('${d['date']??''}  ${d['slot_start']??''}-${d['slot_end']??''}  •  Room ${d['room']??''}\nStatus: $status'
                             '${d['accepted_by_name']!=null?'\nAccepted by: ${d['accepted_by_name']}  (${d['accepted_by_email']??''})':''}'),
                        Wrap(spacing:6, children:[
                          if((d['activity_file_path']??'')!='')
                            FutureBuilder<Uri?>(
                              future:_signedUrl('classfiles', d['activity_file_path']),
                              builder:(_,s)=> s.hasData
                                ? TextButton.icon(onPressed:()=>launchUrl(s.data!), icon:const Icon(Icons.description), label: const Text('Open activity'))
                                : const SizedBox.shrink(),
                            ),
                          if((d['activity_drive_url']??'')!='')
                            TextButton.icon(onPressed:()=>launchUrl(Uri.parse(d['activity_drive_url'])), icon:const Icon(Icons.cloud), label: const Text('Activity (Drive)')),
                          if((d['attendance_file_path']??'')!='')
                            FutureBuilder<Uri?>(
                              future:_signedUrl('classfiles', d['attendance_file_path']),
                              builder:(_,s)=> s.hasData
                                ? TextButton.icon(onPressed:()=>launchUrl(s.data!), icon:const Icon(Icons.fact_check), label: const Text('Attendance'))
                                : const SizedBox.shrink(),
                            ),
                          if((d['attendance_drive_url']??'')!='')
                            TextButton.icon(onPressed:()=>launchUrl(Uri.parse(d['attendance_drive_url'])), icon:const Icon(Icons.cloud_done), label: const Text('Attendance (Drive)')),
                        ]),
                      ]),
                      isThreeLine: true,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children:[
                        if(status=='open') OutlinedButton(onPressed: ()=>_cancel(d['id'] as String), child: const Text('Cancel')),
                        if(status=='accepted') OutlinedButton(onPressed: ()=>_reopen(d['id'] as String), child: const Text('Reopen')),
                      ]),
                    ),
                  );
                },
              );
            },
          ),

          // ACCEPTED BY ME
          StreamBuilder<List<Map<String,dynamic>>>(
            stream: supa.from('requests').stream(primaryKey:['id']).map((rows){
              final me=supa.auth.currentUser!.id;
              final list=rows.where((r)=>r['accepted_by']==me && (r['status']??'')!='completed').toList()
                ..sort((a,b)=>(a['date'] as String).compareTo(b['date'] as String));
              return list;
            }),
            builder:(_,snap){
              if(!snap.hasData) return const Center(child:CircularProgressIndicator());
              final docs=snap.data!;
              if(docs.isEmpty) return const Center(child:Text('Nothing accepted yet.'));
              return ListView.separated(
                padding:const EdgeInsets.all(12),
                itemCount:docs.length, separatorBuilder:(_, __)=>const SizedBox(height:8),
                itemBuilder:(_,i){
                  final d=docs[i];
                  final endAtStr=d['scheduled_end_at'] as String?;
                  final endAt=endAtStr!=null?DateTime.tryParse(endAtStr)?.toUtc():null;
                  final canComplete= endAt!=null && DateTime.now().toUtc().isAfter(endAt) &&
                    ((d['attendance_file_path']??'')!='' || (d['attendance_drive_url']??'')!='');

                  return Card(
                    child: ListTile(
                      leading: _OwnerAvatar(ownerId: d['owner'] as String?),
                      title: Text('${d['subject']??''}  •  ${d['section']??''}'),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start,children:[
                        Text('${d['date']??''}  ${d['slot_start']??''}-${d['slot_end']??''}  •  Room ${d['room']??''}\nOwner: ${d['owner_name']??''}  (${d['owner_email']??''})'),
                        if((d['activity_file_path']??'')!='')
                          FutureBuilder<Uri?>(
                            future:_signedUrl('classfiles', d['activity_file_path']),
                            builder:(_,s)=> s.hasData
                              ? TextButton.icon(onPressed:()=>launchUrl(s.data!), icon:const Icon(Icons.menu_book), label: const Text('Open activity file'))
                              : const SizedBox.shrink(),
                          ),
                        if((d['activity_drive_url']??'')!='')
                          TextButton.icon(onPressed:()=>launchUrl(Uri.parse(d['activity_drive_url'])), icon:const Icon(Icons.cloud), label: const Text('Open activity (Drive)')),
                        Wrap(spacing:6, children:[
                          OutlinedButton.icon(
                            onPressed: ()=>_uploadAttendanceFile(d['id'] as String),
                            icon: const Icon(Icons.upload_file),
                            label: Text((d['attendance_file_path']??'')=='' ? 'Upload attendance' : 'Re-upload attendance'),
                          ),
                          OutlinedButton.icon(
                            onPressed: ()=>_attachDriveUrl(d['id'] as String, isAttendance:true),
                            icon: const Icon(Icons.cloud_upload),
                            label: Text((d['attendance_drive_url']??'')=='' ? 'Attach Drive attendance' : 'Replace Drive attendance'),
                          ),
                          FilledButton(
                            onPressed: canComplete ? ()=>_complete(d['id'] as String) : null,
                            child: const Text('Mark Completed'),
                          ),
                          TextButton(onPressed: ()=>_reopen(d['id'] as String), child: const Text('Give up (reopen)')),
                        ]),
                      ]),
                      isThreeLine: true,
                    ),
                  );
                },
              );
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _uploadAttendanceFile(String requestId) async {
    try{
      final picked=await FilePicker.platform.pickFiles(withData:true);
      if(picked==null){return;}
      final file=picked.files.single; final bytes=file.bytes!; final name=file.name;
      final path='attendance/$requestId/$name';
      await supa.storage.from('classfiles').uploadBinary(
        path, bytes, fileOptions: FileOptions(upsert:true, contentType:_guessContentType(name, bytes)));
      await supa.from('requests').update({'attendance_file_path': path}).eq('id', requestId);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Attendance uploaded.')));
      setState((){});
    }catch(e){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }

  Future<void> _attachDriveUrl(String requestId, {required bool isAttendance}) async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (_) {
      return AlertDialog(
        title: Text(isAttendance ? 'Attach Attendance (Google Drive link)' : 'Attach Activity (Google Drive link)'),
        content: TextField(controller: controller, decoration: const InputDecoration(hintText: 'Paste Google Drive sharing link')),
        actions: [
          TextButton(onPressed: ()=>Navigator.pop(context,false), child: const Text('Cancel')),
          FilledButton(onPressed: ()=>Navigator.pop(context,true), child: const Text('Attach')),
        ],
      );
    });
    if(ok!=true) return;
    final url = controller.text.trim();
    if(url.isEmpty) return;
    try{
      await supa.from('requests').update({
        isAttendance ? 'attendance_drive_url' : 'activity_drive_url': url
      }).eq('id', requestId);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Drive link attached. (Make sure it is shared: “Anyone with the link”).')));
      setState((){});
    }catch(e){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }
}

// -------------- OWNER AVATAR --------------
class _OwnerAvatar extends StatelessWidget {
  final String? ownerId;
  const _OwnerAvatar({required this.ownerId});
  Future<Uri?> _avatarUrl(String uid) async {
    final p = await supa.from('profiles').select('photo_path').eq('id', uid).maybeSingle();
    final path = (p?['photo_path'] ?? '') as String? ?? '';
    if (path.isEmpty) return null;
    final url = await supa.storage.from('avatars').createSignedUrl(path, 120);
    return Uri.tryParse(url);
  }
  @override
  Widget build(BuildContext context) {
    final id = ownerId;
    if (id == null) return const CircleAvatar(child: Icon(Icons.person));
    return FutureBuilder<Uri?>(
      future: _avatarUrl(id),
      builder: (_, snap) {
        if (snap.hasData && snap.data != null) {
          return CircleAvatar(backgroundImage: NetworkImage(snap.data.toString()));
        }
        return const CircleAvatar(child: Icon(Icons.person));
      },
    );
  }
}

// ---------- Pair stats model ----------
class PairStat {
  final String id;
  final String name;
  final String email;
  int total;
  int completed;
  PairStat({required this.id, required this.name, required this.email, this.total = 0, this.completed = 0});
}

// -------------- PROFILE (with History & Stats) --------------
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override State<ProfileScreen> createState()=>_ProfileScreenState();
}
class _ProfileScreenState extends State<ProfileScreen>{
  final _name=TextEditingController();
  final _dept=TextEditingController();
  final _subs=TextEditingController();
  String? _photoPath;
  bool _busy=false; String? _err;

  List<PairStat> _iHelped = [];
  List<PairStat> _helpedMe = [];

  @override void initState(){super.initState(); _loadAll();}

  Future<void> _loadAll() async {
    await Future.wait([_load(), _loadStats()]);
    if (mounted) setState((){});
  }

  Future<void> _load() async {
    final u = supa.auth.currentUser!;
    final p = await supa.from('profiles').select().eq('id',u.id).maybeSingle();
    if (p != null) {
      setState(() {
        _name.text = (p['display_name'] ?? '') as String? ?? '';
        _dept.text = (p['dept'] ?? '') as String? ?? '';
        _subs.text = ((p['subjects'] ?? '') as String? ?? '');
        _photoPath = (p['photo_path'] ?? '') as String?;
      });
    }
  }

  Future<void> _loadStats() async {
    final u = supa.auth.currentUser!;
    final rowsIH = await supa.from('requests')
      .select('owner, owner_name, owner_email, status')
      .eq('accepted_by', u.id);

    final byOwner = <String, PairStat>{};
    for (final r in rowsIH) {
      final id   = (r['owner'] ?? '') as String;
      final name = (r['owner_name'] ?? '') as String? ?? '';
      final mail = (r['owner_email'] ?? '') as String? ?? '';
      if (id.isEmpty) continue;
      final ps = byOwner.putIfAbsent(id, () => PairStat(id: id, name: name, email: mail));
      ps.total += 1;
      if ((r['status'] ?? '') == 'completed') ps.completed += 1;
    }

    final rowsHM = await supa.from('requests')
      .select('accepted_by, accepted_by_name, accepted_by_email, status')
      .eq('owner', u.id)
      .not('accepted_by', 'is', null); // accepted_by IS NOT NULL

    final byHelper = <String, PairStat>{};
    for (final r in rowsHM) {
      final id   = (r['accepted_by'] ?? '') as String;
      final name = (r['accepted_by_name'] ?? '') as String? ?? '';
      final mail = (r['accepted_by_email'] ?? '') as String? ?? '';
      if (id.isEmpty) continue;
      final ps = byHelper.putIfAbsent(id, () => PairStat(id: id, name: name, email: mail));
      ps.total += 1;
      if ((r['status'] ?? '') == 'completed') ps.completed += 1;
    }

    setState(() {
      _iHelped = byOwner.values.toList()..sort((a,b) => (b.completed).compareTo(a.completed));
      _helpedMe = byHelper.values.toList()..sort((a,b) => (b.completed).compareTo(a.completed));
    });
  }

  Future<Uri?> _avatarSigned() async {
    if((_photoPath??'').isEmpty) return null;
    final url = await supa.storage.from('avatars').createSignedUrl(_photoPath!, 120);
    return Uri.tryParse(url);
  }

  Future<void> _uploadAvatar() async {
    final picked = await FilePicker.platform.pickFiles(withData: true, type: FileType.image);
    if (picked == null) return;
    final file = picked.files.single; final bytes = file.bytes!; final name = file.name;
    final uid = supa.auth.currentUser!.id;
    final path = '$uid/$name';
    try {
      await supa.storage.from('avatars').uploadBinary(path, bytes,
        fileOptions: FileOptions(upsert: true, contentType: _guessContentType(name, bytes)));
      setState(() { _photoPath = path; });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _save() async{
    setState(()=>_busy=true);
    try{
      final u=supa.auth.currentUser!;
      await supa.from('profiles').upsert({
        'id':u.id,
        'email':u.email,
        'display_name':_name.text.trim().isEmpty ? (u.email?.split('@').first ?? '') : _name.text.trim(),
        'dept':_dept.text.trim(),
        'subjects':_subs.text.trim(),
        'photo_path': _photoPath,
      });
      if(mounted) Navigator.pop(context,true);
    }catch(e){setState(()=>_err=e.toString());}finally{setState(()=>_busy=false);}
  }

  Widget _statsHeader(String title, List<PairStat> list) {
    final unique = list.length;
    final total = list.fold<int>(0, (p, e) => p + e.total);
    final done  = list.fold<int>(0, (p, e) => p + e.completed);
    return Row(
      children: [
        Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold))),
        Chip(label: Text('People: $unique')),
        const SizedBox(width:6),
        Chip(label: Text('Total: $total')),
        const SizedBox(width:6),
        Chip(label: Text('Completed: $done')),
      ],
    );
  }

  Widget _statsList(List<PairStat> list) {
    if (list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8.0),
        child: Text('No records yet.'),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (_, i) {
        final p = list[i];
        return Card(
          child: ListTile(
            leading: _OwnerAvatar(ownerId: p.id),
            title: Text(p.name.isNotEmpty ? p.name : '(no name)'),
            subtitle: Text(p.email),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Chip(label: Text('${p.total} times')),
                const SizedBox(height: 4),
                Text('${p.completed} completed', style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        );
      },
    );
  }

  @override Widget build(BuildContext c){
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if(_err!=null) Text(_err!, style: const TextStyle(color: Colors.red)),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      FutureBuilder<Uri?>(
                        future: _avatarSigned(),
                        builder: (_, snap) => CircleAvatar(
                          radius: 36,
                          backgroundImage: (snap.hasData && snap.data!=null) ? NetworkImage(snap.data.toString()) : null,
                          child: (snap.hasData && snap.data!=null) ? null : const Icon(Icons.person, size: 36),
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(onPressed: _uploadAvatar, icon: const Icon(Icons.photo_camera), label: const Text('Upload photo')),
                      const SizedBox(height: 12),
                      TextField(controller:_name, decoration: const InputDecoration(labelText:'Full name', border: OutlineInputBorder())),
                      const SizedBox(height:12),
                      TextField(controller:_dept, decoration: const InputDecoration(labelText:'Department', border: OutlineInputBorder())),
                      const SizedBox(height:12),
                      TextField(controller:_subs, decoration: const InputDecoration(labelText:'Subjects (comma-separated)', border: OutlineInputBorder())),
                      const SizedBox(height:16),
                      SizedBox(width:double.infinity, child: FilledButton.icon(onPressed:_busy?null:_save, icon: const Icon(Icons.save), label: Text(_busy?'Saving…':'Save'))),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _statsHeader('I’ve accepted (helped):', _iHelped),
                      const SizedBox(height: 8),
                      _statsList(_iHelped),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _statsHeader('Who accepted my requests:', _helpedMe),
                      const SizedBox(height: 8),
                      _statsList(_helpedMe),
                    ]),
                  ),
                ),
                const SizedBox(height: 24),
                Align(
                  alignment: Alignment.center,
                  child: OutlinedButton.icon(
                    onPressed: _loadStats,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh stats'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// -------------- CREATE REQUEST --------------
class CreateRequest extends StatefulWidget { const CreateRequest({super.key}); @override State<CreateRequest> createState()=>_CreateRequestState(); }
class _CreateRequestState extends State<CreateRequest>{
  final _form=GlobalKey<FormState>();
  final _subject=TextEditingController(), _section=TextEditingController(), _room=TextEditingController(), _note=TextEditingController();
  DateTime _date=DateTime.now(); TimeOfDay _start=const TimeOfDay(hour:10,minute:0), _end=const TimeOfDay(hour:11,minute:0);
  bool _urgent=false; PlatformFile? _activityFile; String? _activityDriveUrl;

  String _fmtDate(DateTime d)=>'${d.year.toString().padLeft(4,'0')}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';
  String _fmtTime(TimeOfDay t)=>'${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}';

  Future<void> _pickDate() async { final p=await showDatePicker(context:context, firstDate:DateTime.now().subtract(const Duration(days:1)), lastDate:DateTime.now().add(const Duration(days:365)), initialDate:_date); if(p!=null) setState(()=>_date=p); }
  Future<void> _pickStart() async { final p=await showTimePicker(context:context, initialTime:_start); if(p!=null) setState(()=>_start=p); }
  Future<void> _pickEnd() async { final p=await showTimePicker(context:context, initialTime:_end); if(p!=null) setState(()=>_end=p); }

  Future<void> _pickActivityFile() async {
    final picked=await FilePicker.platform.pickFiles(withData:true);
    if(picked!=null) setState(()=>_activityFile=picked.files.single);
  }

  Future<void> _attachDriveActivity() async {
    final ctrl=TextEditingController();
    final ok=await showDialog<bool>(context: context, builder:(_)=>AlertDialog(
      title: const Text('Attach Activity from Google Drive'),
      content: TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'Paste Drive sharing link (Anyone with link can view)')),
      actions: [TextButton(onPressed: ()=>Navigator.pop(context,false), child: const Text('Cancel')),
                FilledButton(onPressed: ()=>Navigator.pop(context,true), child: const Text('Attach'))],
    ));
    if(ok==true){ setState(()=>_activityDriveUrl=ctrl.text.trim()); }
  }

  Future<void> _submit() async {
    if(!_form.currentState!.validate()) return;

    final localEnd=DateTime(_date.year,_date.month,_date.day,_end.hour,_end.minute);
    final scheduledEndUtc=localEnd.toUtc().toIso8601String();

    final u=supa.auth.currentUser!;
    final prof = await supa.from('profiles').select('display_name').eq('id', u.id).maybeSingle();
    final ownerName = (prof?['display_name'] ?? (u.email?.split('@').first ?? '')) as String;

    final data={
      'owner':u.id,
      'owner_email':u.email,
      'owner_name': ownerName,
      'subject':_subject.text.trim(),
      'section':_section.text.trim(),
      'date':_fmtDate(_date),
      'slot_start':_fmtTime(_start),
      'slot_end':_fmtTime(_end),
      'room':_room.text.trim(),
      'note':_note.text.trim(),
      'status':'open',
      'is_urgent':_urgent,
      'scheduled_end_at': scheduledEndUtc,
      'activity_drive_url': _activityDriveUrl,
    };

    try{
      final inserted=await supa.from('requests').insert(data).select().maybeSingle();
      if(inserted==null) throw 'Insert failed';
      final reqId=inserted['id'] as String;

      if(_activityFile!=null){
        final bytes=_activityFile!.bytes!; final name=_activityFile!.name;
        final path='activity/$reqId/$name';
        await supa.storage.from('classfiles').uploadBinary(
          path, bytes, fileOptions: FileOptions(upsert:true, contentType:_guessContentType(name, bytes)));
        await supa.from('requests').update({'activity_file_path': path}).eq('id', reqId);
      }

      if(mounted){
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Request posted.')));
        Navigator.of(context).pop(true);
      }
    }catch(e){
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override void dispose(){_subject.dispose();_section.dispose();_room.dispose();_note.dispose();super.dispose();}

  @override
  Widget build(BuildContext context){
    return Scaffold(
      appBar: AppBar(title: const Text('New Substitute Request')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[
            TextFormField(controller:_subject, decoration: const InputDecoration(labelText:'Subject',border:OutlineInputBorder()), validator:(v)=>(v==null||v.trim().isEmpty)?'Required':null),
            const SizedBox(height:12),
            TextFormField(controller:_section, decoration: const InputDecoration(labelText:'Section',border:OutlineInputBorder()), validator:(v)=>(v==null||v.trim().isEmpty)?'Required':null),
            const SizedBox(height:12),
            Row(children:[
              Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.calendar_today), label: Text(_fmtDate(_date)), onPressed:_pickDate)),
              const SizedBox(width:8),
              Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.access_time), label: Text('Start ${_fmtTime(_start)}'), onPressed:_pickStart)),
              const SizedBox(width:8),
              Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.access_time_filled), label: Text('End ${_fmtTime(_end)}'), onPressed:_pickEnd)),
            ]),
            const SizedBox(height:12),
            TextFormField(controller:_room, decoration: const InputDecoration(labelText:'Room',border:OutlineInputBorder())),
            const SizedBox(height:12),
            TextFormField(controller:_note, decoration: const InputDecoration(labelText:'Note (optional)',border:OutlineInputBorder()), minLines:2, maxLines:4),
            const SizedBox(height:12),
            Row(children:[
              Checkbox(value:_urgent, onChanged:(v)=>setState(()=>_urgent=v??false)),
              const Text('Mark as URGENT'),
            ]),
            const SizedBox(height:12),
            Wrap(spacing:8, children: [
              OutlinedButton.icon(onPressed:_pickActivityFile, icon: const Icon(Icons.upload_file), label: Text(_activityFile==null?'Upload activity file':'Change activity file')),
              OutlinedButton.icon(onPressed:_attachDriveActivity, icon: const Icon(Icons.cloud), label: Text(_activityDriveUrl==null||_activityDriveUrl!.isEmpty?'Attach Drive activity':'Change Drive activity')),
            ]),
            const SizedBox(height:16),
            SizedBox(width:double.infinity, child: FilledButton.icon(icon: const Icon(Icons.check), label: const Text('Post Request'), onPressed:_submit)),
          ]),
        ),
      ),
    );
  }
}
