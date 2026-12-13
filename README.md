# QAZTEST PRO — deploy-ready MVP

Қазақ тіліндегі ҚАЗТЕСТ дайындық платформасының бастапқы онлайн нұсқасы. Frontend: React + Vite. Аккаунттар, деректер базасы және серверлік бағалау: Supabase. Хостинг: Vercel немесе Netlify.

## Қазір іске асырылған мүмкіндіктер
- Мұғалім және оқушы рөлдерімен email/құпиясөз арқылы кіру.
- Мұғалім тест пен төрт нұсқалы сұрақтар құрады және жариялайды.
- Мұғалім оқушы аккаунтын ашады (Supabase Edge Function).
- Оқушы жарияланған тесттерді орындайды.
- Жауаптар деректер базасында бағаланады; дұрыс жауаптар оқушы браузеріне жіберілмейді.
- Мұғалім оқушылар мен тест нәтижелерін көреді.
- Оқушы өз нәтижелерінің тарихын көреді.
- Телефонға бейімделген интерфейс.

## 1. Supabase жобасын дайындау
1. https://supabase.com сайтында аккаунт ашып, New project жаса.
2. Project Settings → API ішінен Project URL және anon/public key көшір.
3. SQL Editor → New query ашып, `supabase/schema.sql` файлының толық мазмұнын орында.
4. Authentication → Providers → Email қосулы екенін тексер.
5. Authentication → Users ішінен өз мұғалім аккаунтыңды жаса (немесе алғашқы рет сайтта Sign up қолжетімді болмағандықтан Supabase Dashboard арқылы жаса).
6. SQL Editor-де төмендегі команданы өз мұғалім email-іңмен орында:

```sql
update public.profiles set role='teacher', full_name='Мұғалім' where email='YOUR_EMAIL_HERE';
```

Бұл рөлді тек жоба иесі/әкімші SQL Editor арқылы береді. Оқушы өз рөлін мұғалімге өзгерте алмайды.

## 2. Оқушы аккаунтын ашу функциясы
Supabase CLI орнатылған компьютерде осы жоба бумасында:

```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase functions deploy create-student
```

Функция Supabase `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` ортасын пайдаланады. Service role key-ді ешқашан браузерге немесе Vercel-дің `VITE_` айнымалысына салма.

## 3. Сайтты локалды тексеру
Node.js 20+ қажет.

```bash
npm install
cp .env.example .env
```

`.env` файлын толтыр:

```env
VITE_SUPABASE_URL=https://YOUR_PROJECT.supabase.co
VITE_SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

Сосын:

```bash
npm run dev
```

## 4. Интернетке жариялау (Vercel)
1. Жобаны GitHub репозиторийіне жүкте.
2. https://vercel.com сайтына кіріп, Add New → Project арқылы репозиторийді импортта.
3. Framework preset: Vite; Build command: `npm run build`; Output directory: `dist`.
4. Environment Variables бөліміне `VITE_SUPABASE_URL` және `VITE_SUPABASE_ANON_KEY` енгіз.
5. Deploy бас. Vercel берген `https://...vercel.app` адресі оқушыларға жіберілетін сайт сілтемесі болады.
6. Supabase → Authentication → URL Configuration ішіне Vercel доменін Site URL және Redirect URLs ретінде қос.

## Маңызды шектеулер мен келесі жұмыс
- Бұл — deploy-ready MVP коды, бірақ сайт осы сәтте интернетке жарияланған жоқ. Жариялау үшін сенің Supabase және Vercel аккаунттарыңда жоғарыдағы баптауларды жасау қажет.
- Қазір мұғалімге тест, оқушы аккаунтын ашу және нәтижені көру бар. Оқылым/тыңдалым/жазылым/сөздік қор бөлімдерінің толық тапсырма редакторы, файл/аудио жүктеу, жазылымды мұғалім бағалауы келесі итерацияда жасалады.
- Алғашқы мұғалім рөлін Supabase SQL Editor арқылы ғана тағайында. Service role key-ді ешкімге берме.
- Production қолданар алдында домен, құпиясөз саясаты, backup және privacy notice бапта.
