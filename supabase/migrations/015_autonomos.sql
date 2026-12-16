begin;
create table aeterna_private.autonomous_settings(
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false, maintenance boolean not null default false,
 batch int not null default 4 check(batch between 1 and 4),
 quota int not null default 384 check(quota between 1 and 384),
 last_slot timestamptz, last_run timestamptz, cycle date, processed int not null default 0,
 failures bigint not null default 0, last_error text, failed_at timestamptz
);
insert into aeterna_private.autonomous_settings default values;
create table aeterna_private.autonomous_agents(
 id int primary key, code text generated always as ('AUT-'||id::text) stored unique,
 name text not null unique, persona text not null, style text not null,
 personality text not null, weights int[] not null check(cardinality(weights)=5),
 epithet text, preferences text[] not null, active boolean not null default true,
 due timestamptz not null default '-infinity', last_at timestamptz, activity text,
 steps int not null default 0 check(steps>=0), defenses int not null default 0,
 day int not null default 0, charges int not null default 5 check(charges between 0 and 5),
 recharge timestamptz, trips int not null default 0 check(trips between 0 and 10),
 echoes int not null default 0 check(echoes between 0 and 2),
 farms int not null default 0 check(farms between 0 and 4), collecting timestamptz,
 used bit(100) not null default 0::bit(100), rare_used boolean not null default false,
 mission boolean not null default false, gear jsonb not null default '{"runeInventory":[],"equippedRunes":[]}'
);
create index autonomous_due on aeterna_private.autonomous_agents(due,id) where active;
create table aeterna_private.autonomous_actions(
 agent int references aeterna_private.autonomous_agents, slot timestamptz,
 day int not null, activity text not null, points int not null, detail jsonb,
 news text, primary key(agent,slot)
);
create index autonomous_news on aeterna_private.autonomous_actions(slot desc) where news is not null;
create table aeterna_private.autonomous_archive(
 era int,agent int,final_state jsonb not null,journal jsonb not null,primary key(era,agent)
);
alter table aeterna_private.autonomous_agents enable row level security;
alter table aeterna_private.autonomous_settings enable row level security;
alter table aeterna_private.autonomous_actions enable row level security;
alter table aeterna_private.autonomous_archive enable row level security;
revoke all on aeterna_private.autonomous_agents,aeterna_private.autonomous_settings,
 aeterna_private.autonomous_actions,aeterna_private.autonomous_archive from public,anon,authenticated;

create function aeterna_private.seed_agents() returns void language sql set search_path='' as $$
 insert into aeterna_private.autonomous_agents(id,name,persona,style,personality,weights,epithet,preferences) values
 (1,'Aelion','alvor','Sentinela','Explorador','{20,95,65,75,40}',null,'{Fortuna,Vitalidade}'),
 (2,'Veyrak','alvor','Sombra','Oportunista','{65,70,35,85,95}',null,'{Fortuna,Sabedoria}'),
 (3,'Nocthar','nyxel','Arcanista','Estrategista','{45,80,45,98,65}','O Oráculo do Infinito','{Sabedoria,Vitalidade}'),
 (4,'Umbriel','nyxel','Sombra','Misterioso','{30,85,15,95,50}',null,'{Guardião,Sabedoria}'),
 (5,'Drakhor','ametis','Bastião','Conquistador','{95,40,30,65,85}',null,'{Vitalidade,Guardião}'),
 (6,'Amethyr','ametis','Bastião','Guardião','{35,45,85,85,50}',null,'{Fortuna,Vitalidade}'),
 (7,'Leonar','solis','Bastião','Guerreiro','{90,45,55,50,60}',null,'{Fortuna,Sabedoria}'),
 (8,'Aurion','solis','Sentinela','Líder','{65,50,95,85,65}',null,'{Sabedoria,Vitalidade}'),
 (9,'Vaelis','zefiro','Sentinela','Aventureiro','{35,98,65,40,55}',null,'{Guardião,Sabedoria}'),
 (10,'Sylphar','zefiro','Sombra','Infiltrador','{70,80,20,85,80}',null,'{Vitalidade,Guardião}'),
 (11,'Elowen','florael','Arcanista','Pacifista','{5,75,90,80,25}',null,'{Fortuna,Vitalidade}'),
 (12,'Thalorn','florael','Bastião','Protetor','{40,55,90,85,35}',null,'{Fortuna,Sabedoria}'),
 (13,'Ignathor','coralim','Arcanista','Agressivo','{98,35,15,25,70}',null,'{Sabedoria,Vitalidade}'),
 (14,'Pyrak','coralim','Sombra','Vingativo','{90,45,25,70,65}',null,'{Guardião,Sabedoria}'),
 (15,'Seraphine','rosalia','Arcanista','Diplomata','{10,50,98,90,55}',null,'{Vitalidade,Guardião}'),
 (16,'Auralis','rosalia','Sentinela','Justiceira','{65,55,80,75,35}',null,'{Fortuna,Vitalidade}'),
 (17,'Nereon','aquaris','Sombra','Negociador','{20,65,95,90,95}',null,'{Fortuna,Sabedoria}'),
 (18,'Thalassa','aquaris','Arcanista','Sobrevivente','{40,80,50,95,70}',null,'{Sabedoria,Vitalidade}'),
 (19,'Rubrakar','rubion','Sentinela','Acumulador','{45,50,35,90,98}',null,'{Guardião,Sabedoria}'),
 (20,'Garneth','rubion','Bastião','Territorial','{80,25,40,85,90}',null,'{Vitalidade,Guardião}')
 on conflict(id) do nothing
$$;
select aeterna_private.seed_agents();

-- O mesmo fechamento transacional de roll_world arquiva só o ciclo automático.
create function aeterna_private.close_agents() returns trigger language plpgsql set search_path='' as $$
begin
 insert into aeterna_private.autonomous_archive
 select new.era,a.id,to_jsonb(a),coalesce((select jsonb_agg(to_jsonb(h)-'agent' order by slot)
   from aeterna_private.autonomous_actions h where h.agent=a.id),'[]')
 from aeterna_private.autonomous_agents a on conflict do nothing;
 delete from aeterna_private.autonomous_actions;
 update aeterna_private.autonomous_agents set due='-infinity',last_at=null,activity=null,
  steps=0,defenses=0,day=0,charges=5,recharge=null,trips=0,echoes=0,farms=0,used=0::bit(100),rare_used=false,collecting=null,mission=false,
  gear='{"runeInventory":[],"equippedRunes":[]}';
 return new;
end $$;
create trigger autonomous_close after insert on aeterna_private.era_end
 for each row execute function aeterna_private.close_agents();

-- Escolha cega, sem examinar as respostas. Os 100 enredos de expedição têm qualidades 0, 1 e 2.
create function aeterna_private.agent_turn(a aeterna_private.autonomous_agents,d int,t timestamptz)
returns boolean language plpgsql set search_path='' as $$
declare
 w int[]:=a.weights;
 gain int:=0; kind text; info jsonb; notice text;
 period interval; gained int; rounds int; score int; pick int; scene record; allow_rare boolean; prompt_no int;
 drop_rate float:=0; roll float; rarity int; item text; rune jsonb;
 hour_local int:=extract(hour from t at time zone 'America/Sao_Paulo');
 first_today boolean:=a.day<>d;
 farm_weight int:=w[4]+w[5]; explore_weight int:=w[1]+w[2]; mission_weight int:=w[3]+w[2];
begin
 if d not between 1 and 59 or a.due>t or not a.active then return false; end if;
 if first_today then
   a.day:=d; a.rare_used:=false; a.trips:=0; a.echoes:=0; a.mission:=false;
   a.farms:=(a.collecting is not null)::int; a.charges:=5; a.recharge:=null;
 end if;
 period:=make_interval(secs=>600-30*aeterna_private.rune_bonus(a.gear,'Vitalidade'));
 if a.recharge<=t then
   gained:=1+floor(extract(epoch from t-a.recharge)/extract(epoch from period))::int;
   a.charges:=least(5,a.charges+gained);
   a.recharge:=case when a.charges<5 then a.recharge+period*gained end;
 end if;
 if a.collecting is not null then
   if a.collecting>t then return false; end if;
   kind:='coleta'; gain:=8; drop_rate:=.08; a.collecting:=null;
 else
   if (hour_local+24-(a.id*7%24))%24<5 or random()<w[4]*.0007 then
     update aeterna_private.autonomous_agents set due=t+make_interval(mins=>45+w[4]),activity='descanso',last_at=t where id=a.id;
     return false;
   end if;
   if a.farms>=4 then farm_weight:=0; end if;
   if a.trips>=10 or a.charges=0 then explore_weight:=0; end if;
   if a.mission then mission_weight:=0; end if;
   roll:=random()*(farm_weight+explore_weight+mission_weight);
   if roll<farm_weight then
     kind:='campo'; a.farms:=a.farms+1; a.collecting:=t+interval '150 seconds';
   elsif roll<farm_weight+explore_weight then
     kind:='expedição'; a.trips:=a.trips+1; a.charges:=a.charges-1;
     a.recharge:=coalesce(a.recharge,t+period);
     rounds:=case when d<=5 then 3 when d<=20 then 4 when d<=44 then 5 else 6 end;
     score:=0; info:='[]';
     for i in 1..rounds loop
       -- A decisão precede a leitura da qualidade. Nenhum acesso ao Pulso.
       pick:=1+floor(random()*3)::int;
       allow_rare:=not a.rare_used and random()<.06;
       select * into scene from (values
(0,'df-exp-001',1,'',false,'201'),
(1,'df-exp-002',6,'',false,'021'),
(2,'df-exp-003',1,'',false,'021'),
(3,'df-exp-004',6,'',false,'120'),
(4,'df-exp-005',6,'',false,'021'),
(5,'df-exp-006',1,'',false,'021'),
(6,'df-exp-007',21,'',false,'210'),
(7,'df-exp-008',1,'',false,'021'),
(8,'df-exp-009',1,'',false,'021'),
(9,'df-exp-010',6,'',false,'210'),
(10,'df-exp-011',1,'',false,'021'),
(11,'df-exp-012',1,'',false,'021'),
(12,'df-exp-b1',21,'',false,'210'),
(13,'df-exp-b2',6,'',false,'201'),
(14,'df-exp-b3',21,'',false,'201'),
(15,'df-exp-b4',1,'',false,'210'),
(16,'df-exp-b5',1,'',false,'201'),
(17,'df-exp-b6',6,'',false,'210'),
(18,'df-exp-b7',21,'',false,'210'),
(19,'df-exp-b8',1,'',false,'201'),
(20,'df-exp-b9',21,'',false,'021'),
(21,'df-exp-b10',21,'',false,'210'),
(22,'df-exp-b11',1,'',false,'201'),
(23,'df-exp-b12',6,'',false,'201'),
(24,'df-exp-style-1',1,'Bastião',false,'201'),
(25,'df-exp-style-2',6,'Bastião',false,'201'),
(26,'df-exp-style-3',21,'Bastião',false,'210'),
(27,'df-exp-style-4',1,'Sombra',false,'201'),
(28,'df-exp-style-5',6,'Sombra',false,'201'),
(29,'df-exp-style-6',21,'Sombra',false,'210'),
(30,'df-exp-style-7',1,'Sentinela',false,'201'),
(31,'df-exp-style-8',6,'Sentinela',false,'201'),
(32,'df-exp-style-9',21,'Sentinela',false,'210'),
(33,'df-exp-style-10',1,'Arcanista',false,'201'),
(34,'df-exp-style-11',6,'Arcanista',false,'201'),
(35,'df-exp-style-12',21,'Arcanista',false,'210'),
(36,'df-exp-c1',1,'',false,'210'),
(37,'df-exp-c2',6,'',false,'210'),
(38,'df-exp-c3',21,'',false,'210'),
(39,'df-exp-c4',1,'',false,'210'),
(40,'df-exp-c5',6,'',false,'210'),
(41,'df-exp-c6',21,'',false,'210'),
(42,'df-exp-pao',1,'',false,'210'),
(43,'df-exp-marimba',1,'',false,'210'),
(44,'df-exp-bolhas',1,'',false,'210'),
(45,'df-exp-salina',1,'',false,'210'),
(46,'df-exp-roda',1,'Bastião',false,'210'),
(47,'df-exp-pipa',1,'Sombra',false,'210'),
(48,'df-exp-bruma',1,'Sentinela',false,'210'),
(49,'df-exp-geada',1,'Arcanista',false,'210'),
(50,'df-exp-tenda',1,'',false,'210'),
(51,'df-exp-sombra',1,'',false,'210'),
(52,'df-exp-sopa',1,'',false,'210'),
(53,'df-exp-balsa',1,'',false,'210'),
(54,'df-exp-vulcao',1,'',true,'210'),
(55,'df-exp-perfume',1,'',false,'210'),
(56,'df-exp-eco',1,'',false,'210'),
(57,'df-exp-argila',1,'',false,'210'),
(58,'df-exp-treno',1,'',false,'210'),
(59,'df-exp-correio',1,'',false,'210'),
(60,'df-exp-fonte',1,'',false,'210'),
(61,'df-exp-pintura',1,'',false,'210'),
(62,'df-exp-frete',6,'',false,'210'),
(63,'df-exp-autor',6,'',false,'210'),
(64,'df-exp-rumor',6,'',false,'210'),
(65,'df-exp-papel',6,'',false,'210'),
(66,'df-exp-vaia',6,'',false,'210'),
(67,'df-exp-vinho',6,'',false,'210'),
(68,'df-exp-pista',6,'Bastião',false,'210'),
(69,'df-exp-fita',6,'Sombra',false,'210'),
(70,'df-exp-vinco',6,'Sentinela',false,'210'),
(71,'df-exp-cinza',6,'Arcanista',false,'210'),
(72,'df-exp-dueto',6,'',false,'210'),
(73,'df-exp-chuva',6,'',false,'210'),
(74,'df-exp-horta',6,'',false,'210'),
(75,'df-exp-jornal',6,'',false,'210'),
(76,'df-exp-estacao',6,'',false,'210'),
(77,'df-exp-pouso',6,'',false,'210'),
(78,'df-exp-neve',6,'',false,'210'),
(79,'df-exp-mergulho',6,'',true,'210'),
(80,'df-exp-urna',21,'',false,'210'),
(81,'df-exp-salario',21,'',false,'210'),
(82,'df-exp-exilio',21,'',false,'210'),
(83,'df-exp-busto',21,'',false,'210'),
(84,'df-exp-alfandega',21,'Sombra',false,'210'),
(85,'df-exp-arena',21,'Bastião',false,'210'),
(86,'df-exp-vigilia',21,'Sentinela',false,'210'),
(87,'df-exp-moncao',21,'Arcanista',false,'210'),
(88,'df-exp-biblioteca',21,'',false,'210'),
(89,'df-exp-dique',21,'',false,'210'),
(90,'df-exp-resina',21,'',false,'210'),
(91,'df-exp-coroa',21,'',false,'210'),
(92,'df-exp-refugio',21,'',false,'210'),
(93,'df-exp-abismo',21,'',false,'210'),
(94,'df-exp-patente',21,'',false,'210'),
(95,'df-exp-relogio',21,'',false,'210'),
(96,'df-exp-embaixada',21,'',false,'210'),
(97,'df-exp-sociedade',21,'',false,'210'),
(98,'df-exp-fome',21,'',false,'210'),
(99,'df-exp-celeste',21,'',true,'210')
       ) v(idx,id,opening,style,rare,qualities)
       where opening<=d and style in ('',a.style) and (not rare or not a.rare_used)
       order by get_bit(a.used,idx), (rare and not allow_rare),random() limit 1;
       if get_bit(a.used,scene.idx)=1 then a.used:=0::bit(100); end if;
       a.used:=set_bit(a.used,scene.idx,1);
       a.rare_used:=a.rare_used or scene.rare;
       score:=score+substr(scene.qualities,pick,1)::int;
       info:=info||jsonb_build_array(jsonb_build_array(scene.id,pick));
     end loop;
     gain:=(case when score<.8*rounds then 9 when score<1.6*rounds then 14 else 19 end)
       *(case when d<=5 then 2 else 1 end)+least(3,aeterna_private.rune_bonus(a.gear,'Sabedoria'));
     if a.echoes<2 and random()<.18 then a.echoes:=a.echoes+1; gain:=gain+8; end if;
     info:=jsonb_build_object('escolhas',info,'pontos',score); drop_rate:=.15;
     if a.trips=10 then notice:='completou dez expedições no dia'; end if;
   elsif mission_weight>0 then
     kind:='missão';
     -- Relato da missão escrita diária, uma por estilo, com vocabulário fechado.
     prompt_no:=case when d<=5 then d when d<=20 then 6+(d-6)%5 else 11+(d-21)%5 end;
     info:=jsonb_build_object('ciclo',1+(d-1)%2,'estilo',a.style,'pergunta',prompt_no,'relato',
       (case a.style
       when 'Bastião' then array[
        'Apoiei a estante com calços.','Sustentei o centro da ponte.','Deslizei a caixa sobre roletes.','Examinei cada dobradiça.','Equilibrei os dois lados.',
        'Mantive a base firme.','Combinei turnos de oficina.','Isolei a área da fissura.','Mantive livre a passagem.','Pedi termos claros para a garantia.',
        'Dividi a tribuna em setores.','Consultei os dois lados da fronteira.','Observei o acesso mais exposto.','Separei horários de chegada.','Propus uma escolha aberta.']
       when 'Sombra' then array[
        'Ocultei a surpresa entre as fitas.','Contornei a faixa de pó.','Girei com a fita bem alta.','Segui a corrente de ar.','Segui o movimento das fitas.',
        'Preferi o caminho discreto.','Devolvi o envelope lacrado.','Ofereci uma troca de registros.','Comparei relatos independentes.','Alternei os tempos da dança.',
        'Guardei o segredo do acordo.','Entrei com meu próprio nome.','Escolhi um único contrato.','Mostrei os registros originais.','Limitei a duração do pacto.']
       when 'Sentinela' then array[
        'Procurei a tinta ainda fresca.','Observei a cor da nuvem.','Aguardei a próxima passagem.','Busquei marcas no musgo.','Alinhei as lentes pela estrela.',
        'Observei a linha de chegada de lado.','Registrei os dois sinais.','Dividi o vale em setores.','Esperei o alvo ficar visível.','Pedi evidências ao fiscal.',
        'Conferi os horários no livro.','Mostrei minhas anotações.','Pedi confirmação à outra torre.','Apresentei as duas versões.','Organizei sinais entre bairros.']
       else array[
        'Reuni as letras por ressonância.','Iluminei os sulcos com magia.','Dissipei o excesso de energia.','Testei um prisma por vez.','Conjurei um foco de luz.',
        'Projetei as ondas no fundo.','Dissipei a névoa sobre as boias.','Partilhei apenas um trecho.','Interrompi a fonte do feitiço.','Verifiquei o selo do prisma.',
        'Negociei um prazo menor.','Pedi acesso para os demais.','Exigi um registro completo.','Recusei emprestar minha voz.','Conferi os registros da pesquisa.']
       end)[prompt_no]);
     if length(info->>'relato')<12 then raise exception 'relato inválido'; end if;
     a.mission:=true; gain:=case when d<=5 then 50 else 25 end;
     if a.id%5=d%5 then notice:='concluiu a missão escrita'; end if;
   else
     update aeterna_private.autonomous_agents set due=t+interval '1 hour',activity='descanso',last_at=t where id=a.id;
     return false;
   end if;
 end if;
 if drop_rate>0 and random()<drop_rate+.005*aeterna_private.rune_bonus(a.gear,'Fortuna') then
   roll:=random()*100;
   rarity:=case when roll<50 then 0 when roll<77 then 1 when roll<92 then 2 when roll<98 then 3 when roll<99.8 then 4 else 5 end;
   item:=(array['Fúria','Guardião','Fortuna','Sabedoria','Vitalidade','Abissal','Divindade'])[1+floor(random()*7)::int];
   rune:=jsonb_build_object('type',item,'rarity',rarity,'instanceId',gen_random_uuid());
   a.gear:=jsonb_set(a.gear,'{runeInventory}',(a.gear->'runeInventory')||jsonb_build_array(rune));
   -- O inventário completo é o registro de drops no diário da Era. Como as
   -- preferências são fixas, basta comparar as duas melhores com a nova.
   select jsonb_build_object('runeInventory',jsonb_agg(r),'equippedRunes',jsonb_agg(r->'instanceId')) into a.gear from (
     select r from jsonb_array_elements(a.gear->'runeInventory') r
     order by (25*(1<<(r->>'rarity')::int)+case when r->>'type'=any(a.preferences) then 55
       when r->>'type'='Guardião' then (w[4]+w[1])/4 else 0 end) desc,r->>'instanceId' limit 2
   ) best;
   info:=coalesce(info,'{}')||jsonb_build_object('runa',rune);
   if rarity>=2 then notice:='encontrou uma runa de '||item; end if;
 end if;
 if first_today and d in (6,21,45) then notice:='alcançou '||case d when 6 then 'a Juventude' when 21 then 'a Maioridade' else 'o Limiar' end; end if;
 insert into aeterna_private.autonomous_actions values(a.id,date_bin('15 minutes',t,'2000-01-01'),d,kind,gain,info,notice);
 update aeterna_private.autonomous_agents set steps=a.steps+gain,day=d,charges=a.charges,recharge=a.recharge,
   used=a.used,rare_used=a.rare_used,trips=a.trips,echoes=a.echoes,farms=a.farms,collecting=a.collecting,gear=a.gear,mission=a.mission,
   activity=kind,last_at=t,due=coalesce(a.collecting,t+make_interval(mins=>15+(100-w[5])/2+floor(random()*w[4])::int))
   where id=a.id;
 return true;
end $$;

create function aeterna_private.agent_tick(t timestamptz default now()) returns int
language plpgsql security definer set search_path='' as $$
declare
 s aeterna_private.autonomous_settings;
 a aeterna_private.autonomous_agents;
 cal record; qty int:=0;
 cycle_date date:=(t at time zone 'UTC'-interval '10 hours')::date;
 bucket timestamptz:=date_bin('15 minutes',t,'2000-01-01');
begin
 if not exists(select from aeterna_private.autonomous_settings where enabled and not maintenance) then return 0; end if;
 if not pg_try_advisory_xact_lock(7283115) then return 0; end if;
 perform 1 from aeterna_private.world for share;
 select * into s from aeterna_private.autonomous_settings for update;
 if not s.enabled or s.maintenance or s.last_slot>=bucket then return 0; end if;
 select * into cal from aeterna_private.calendar_at(t);
 -- A virada e a recuperação continuam sob responsabilidade do cron da 008/011.
 if cal.era<>(select current_era from aeterna_private.world) then return 0; end if;
 if s.cycle is distinct from cycle_date then s.processed:=0; end if;
 if cal.day<=59 and s.processed<s.quota then
   for a in select * from aeterna_private.autonomous_agents where active and due<=t
     order by due,id limit least(s.batch,s.quota-s.processed) for update skip locked loop
     begin
       if aeterna_private.agent_turn(a,cal.day,t) then qty:=qty+1; end if;
     exception when others then
       s.failures:=s.failures+1; s.last_error:=sqlstate; s.failed_at:=t;
       update aeterna_private.autonomous_agents set due=t+interval '30 minutes' where id=a.id;
     end;
   end loop;
 end if;
 update aeterna_private.autonomous_settings set last_slot=bucket,last_run=t,cycle=cycle_date,
  processed=s.processed+qty,failures=s.failures,last_error=s.last_error,failed_at=s.failed_at;
 return qty;
end $$;

create function public.agent_admin(config jsonb default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare s aeterna_private.autonomous_settings;
begin
 if (public.asc_admin() and public.pin_ready()) is not true then raise insufficient_privilege; end if;
 if config is not null then
   update aeterna_private.autonomous_settings set enabled=(config->>'enabled')::boolean,
    maintenance=(config->>'maintenance')::boolean,batch=(config->>'batch')::int,quota=(config->>'quota')::int;
 end if;
 select * into s from aeterna_private.autonomous_settings;
 return to_jsonb(s)||jsonb_build_object(
  'population',(select count(*) from aeterna_private.autonomous_agents where active),
  'processed',case when s.cycle=(now() at time zone 'UTC'-interval '10 hours')::date then s.processed else 0 end,
  'next',case when s.enabled and not s.maintenance then date_bin('15 minutes',now(),'2000-01-01')+interval '15 minutes' end);
end $$;

create function aeterna_private.agent_profiles() returns setof jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('code',a.code,'agent',true,'name',a.name,'creatureId',a.persona,
   'style',a.style,'personality',a.personality,'defenses',a.defenses,'epithet',a.epithet,'steps',a.steps,
   'activity',case when cal.day>=60 then 'repouso' else a.activity end,'last',a.last_at,
   'years',least(18,floor(round(cal.day*6570.0/59)/365)::int),
   'protection',(select max(protected_until) from aeterna_private.conflicts where target=a.code and era=cal.era),
   'power',500+20*cal.day+coalesce(g.power,0),'runes',g.runes,
   'history',(select jsonb_agg(h) from (select day,activity,points from aeterna_private.autonomous_actions
       where agent=a.id order by slot desc limit 3) h))
 from aeterna_private.autonomous_agents a cross join aeterna_private.calendar_at(now()) cal
 cross join lateral (select sum(25*(1<<(r->>'rarity')::int)) power,
     jsonb_agg(jsonb_build_object('type',r->>'type','rarity',r->'rarity')) runes
     from jsonb_array_elements(a.gear->'runeInventory') r where a.gear->'equippedRunes' ? (r->>'instanceId')) g
 where a.active and cal.era=(select current_era from aeterna_private.world)
$$;
create function public.kingdom_profiles() returns setof jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if public.pin_ready() is not true then raise insufficient_privilege; end if;
 return query select to_jsonb(p) from public.world_profiles() p;
 return query select * from aeterna_private.agent_profiles();
end $$;

-- Dois destaques no máximo, somente no Arauto, sem consulta extra.
create function aeterna_private.agent_news() returns table(player_name text,milestone text,occurred_at timestamptz)
language sql stable set search_path='' as $$
 select a.name,'auto-'||h.news,h.slot from aeterna_private.autonomous_actions h
 join aeterna_private.autonomous_agents a on h.agent=a.id
 where h.news is not null and h.slot>now()-interval '24 hours' and a.active
 order by h.slot desc,a.id limit 2
$$;
revoke all on function aeterna_private.agent_turn(aeterna_private.autonomous_agents,int,timestamptz),
 aeterna_private.seed_agents(),aeterna_private.close_agents(),aeterna_private.agent_tick(timestamptz),
 aeterna_private.agent_profiles(),aeterna_private.agent_news(),public.agent_admin(jsonb),public.kingdom_profiles()
 from public,anon,authenticated;
grant execute on function public.agent_admin(jsonb),public.kingdom_profiles() to authenticated;
create function aeterna_private.resolve_raid(human uuid,my_code text,other_code text,team_mode boolean,request_id uuid,expected timestamptz)
returns jsonb language plpgsql set search_path='' as $$
declare
  bot aeterna_private.autonomous_agents;
  a public.chronicles;
  b public.chronicles;
  cal record;
  team_ok boolean;
  covered boolean;
  win boolean;
  reward int;
  chance numeric;
  ts timestamptz;
  result jsonb;
begin
  if human is null or my_code=other_code then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  -- Mesma ordem de bloqueio, inclusive em ataques cruzados.
  perform 1 from public.chronicles where chronicle_code in (my_code,other_code) order by chronicle_code for update;
  select * into a from public.chronicles where owner_id=human and chronicle_code=my_code;
  select * into b from public.chronicles where owner_id is not null and chronicle_code=other_code;
  if a.owner_id is null then raise insufficient_privilege; end if;
  if other_code like 'AUT-%' then
    select * into strict bot from aeterna_private.autonomous_agents where code=other_code and active for update;
    b.chronicle_code:=bot.code; b.steps:=bot.steps; b.dados_json:=bot.gear;
  elsif b.owner_id is null or a.owner_id=b.owner_id then raise insufficient_privilege; end if;
  if a.last_seen is distinct from expected then raise serialization_failure; end if;
  ts:=clock_timestamp();
  select * into cal from aeterna_private.calendar_at(ts);
  if cal.era<>(select current_era from aeterna_private.world) or cal.day not between 6 and 59
     or a.real_day<>cal.day or aeterna_private.safe_until(b)>ts
     or exists(select from aeterna_private.presence_rules where code=my_code and legacy_until>ts)
     or b.steps<80 or coalesce((b.dados_json->>'raptureDay')::int,0)>0
     or coalesce((a.dados_json->>'raptureDay')::int,0)>0
     then raise exception 'protected'; end if;
  if (a.dados_json->'alliance'->>'name' = b.dados_json->'alliance'->>'name')
    or a.dados_json->'alliance'->'members' ? other_code or b.dados_json->'alliance'->'members' ? my_code
    then raise exception 'ally'; end if;
  if exists(select from aeterna_private.partners p join aeterna_private.partners q
      on p.actor=q.target and p.target=q.actor and p.era=q.era
      where p.actor=my_code and p.target=other_code and p.era=cal.era)
    then raise exception 'ally'; end if;
  select exists(select from aeterna_private.partners p join aeterna_private.partners q
    on p.actor=q.target and p.target=q.actor and p.era=q.era
    where p.actor=other_code and p.era=cal.era) into covered;
  select exists(select from aeterna_private.partners p join aeterna_private.partners q
    on p.actor=q.target and p.target=q.actor and p.era=q.era
    join public.chronicles partner on partner.chronicle_code=p.target
    join aeterna_private.unlocked u on u.owner_id=partner.owner_id
    where p.actor=my_code and p.era=cal.era and u.game_seen_at>ts-interval '5 minutes') into team_ok;
  if team_mode and not team_ok then raise exception 'team required'; end if;
  if (select count(*) from aeterna_private.conflicts where era=cal.era and day=cal.day and actor=my_code and team=team_mode)
    >=(case when team_mode then 4 else 3 end) then raise exception 'daily quota'; end if;
  if exists(select from aeterna_private.conflicts where era=cal.era and day=cal.day and actor=other_code and target=my_code)
    then raise exception 'reciprocal'; end if;
  chance:=.65+.02*(case when team_mode then 0 else aeterna_private.rune_bonus(a.dados_json,'Fúria') end)
    +case when team_mode then .05 else 0 end;
  win:=random()<chance;
  reward:=case when win then least(b.steps,greatest(80,80+floor(random()*81)::int-
      case when team_mode then 5*aeterna_private.rune_bonus(b.dados_json,'Guardião') else 0 end))
      else -least(a.steps,case when team_mode then 30 else 45 end) end;
  insert into aeterna_private.conflicts values(request_id,cal.era,cal.day,my_code,other_code,team_mode,win,b.last_seen,reward,ts,
    ts+interval '30 minutes');
  if covered then
    insert into aeterna_private.presence_rules(code,safe_until) values(other_code,ts+interval '90 minutes')
    on conflict(code) do update set safe_until=greatest(aeterna_private.presence_rules.safe_until,excluded.safe_until);
  end if;
  update public.chronicles set steps=steps+reward,raids_won=raids_won+win::int,last_seen=ts,
    dados_json=dados_json||jsonb_build_object('steps',steps+reward,'raidsWon',raids_won+win::int,
      case when team_mode then 'teamRaidsToday' else 'soloRaidsToday' end,
      (select count(*) from aeterna_private.conflicts where era=cal.era and day=cal.day and actor=my_code and team=team_mode))
    where chronicle_code=my_code returning jsonb_build_object('last_seen',last_seen,'amount',reward,'won',win,'snapshot',dados_json) into result;
  if bot.id is not null then
    update aeterna_private.autonomous_agents set steps=steps-reward,defenses=defenses+(not win)::int
      where id=bot.id;
  else
  update public.chronicles set steps=steps-reward,defenses_won=defenses_won+(not win)::int,last_seen=ts,
    dados_json=dados_json||jsonb_build_object('steps',steps-reward,'defensesWon',defenses_won+(not win)::int)
    where chronicle_code=other_code;
  end if;
  return result;
end $$;


revoke all on function aeterna_private.resolve_raid(uuid,text,text,boolean,uuid,timestamptz) from public,anon,authenticated;
create or replace function public.realm_raid(my_code text,other_code text,team_mode boolean,request_id uuid,expected timestamptz)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if public.pin_ready() is not true then raise insufficient_privilege; end if;
 return aeterna_private.resolve_raid(auth.uid(),my_code,other_code,team_mode,request_id,expected);
end $$;

create or replace function public.recent_realm_events() returns table(player_name text,milestone text,occurred_at timestamptz)
language sql stable security definer set search_path='' as $$
 select * from (
   select p.player_name::text,e.milestone,e.occurred_at
   from aeterna_private.realm_events e join public.chronicles p on p.chronicle_code=e.code
   where p.owner_id is not null or exists(select from aeterna_private.finalists f where f.code=e.code)
   union all select * from aeterna_private.agent_news()
 ) all_events where (select public.pin_ready())
 order by occurred_at desc,milestone,player_name limit 15
$$;
select cron.schedule('aeterna-agents','*/15 * * * *','select aeterna_private.agent_tick()');
commit;
