# order-service: hexagonalt Quarkus-skelett

*[English version](README.md)*

Ports och adapters med Quarkus, MapStruct, Lombok och PostgreSQL (Liquibase).

```
domain/                   Order-aggregat, värdeobjekt, regler. Rent Java (+ Lombok, endast vid kompilering)
application/              port/in (use cases), port/out (OrderRepository), service/ (implementationer av use cases, @Transactional)
adapter-in-rest/          JAX-RS-resurs, request/response-DTO:er, MapStruct-mapper, exception -> HTTP-mappning
adapter-out-persistence/  JPA-entitet, Panache-repository, MapStruct-mapper, portimplementation, Liquibase-changelogs
bootstrap/                Quarkus-plugin, application.properties, producers (Clock), @QuarkusTest + ArchUnit
```

Beroenden pekar inåt: `bootstrap -> adapters -> application -> domain`. Maven garanterar modulriktningen;
`ArchitectureTest` garanterar resten (ingen JPA eller Quarkus i kärnan, adaptrarna är oberoende av varandra).

## Snabbstart

Kräver JDK 21+, Maven 3.9+ och Docker eller Podman igång (för Dev Services — se "Köra" nedan).

```bash
mvn install                                  # bygg + alla tester (startar en tillfällig PostgreSQL)
mvn -f bootstrap/pom.xml quarkus:dev         # dev-läge, live reload, kortlivad PostgreSQL på en slumpmässig port
```

```bash
curl -i -X POST localhost:8080/orders -H 'Content-Type: application/json' \
  -d '{"customerId":"c-1","lines":[{"productId":"p-1","quantity":2,"unitPrice":99.50}]}'
curl localhost:8080/orders/<id>
```

Det är hela den gyllene vägen utan någon uppsättning — Dev Services provisionerar och rensar PostgreSQL
åt dig. Läs vidare för arkitekturen, hur man istället pekar mot en beständig lokal databas, och hur man
använder detta repo som en mall för din egen tjänst.

## Arkitektur, på helikopternivå: ports och adapters

Detta är en implementation av **Ports and Adapters** (även kallat **Hexagonal Architecture**), mönstret
bakom det som Robert C. Martin populariserade som **Clean Architecture**. Idén i en mening: affärsreglerna
ska inte veta att ett ramverk, en databas eller ett nätverksprotokoll existerar.

- **Domain + application är "insidan."** De innehåller affärsreglerna (`Order`, dess invarianter, de
  use cases som verkar på den) och ingenting annat — inget Quarkus, ingen JPA, ingen JAX-RS. De vet inte
  och bryr sig inte om huruvida de drivs av ett REST-anrop, en meddelandekö eller ett test.
- **En port är ett interface som ägs av insidan**, och som beskriver en förmåga den behöver eller erbjuder,
  utan att säga hur. `port/in` (t.ex. `PlaceOrderUseCase`) är "vad utsidan kan be insidan att göra."
  `port/out` (t.ex. `OrderRepository`) är "vad insidan behöver från utsidan," som t.ex. persistens.
- **En adapter är en konkret implementation som finns på utsidan** och som kopplas in i en port.
  `adapter-in-rest` anpassar inkommande HTTP-anrop till anrop på ett `port/in`-interface.
  `adapter-out-persistence` anpassar ett `port/out`-interface till faktiska SQL/JPA-anrop. Adaptrar beror
  på portarna; portarna (och allt som finns innanför dem) beror aldrig på adaptrarna.
- **Varför bry sig:** du kan byta ut REST mot gRPC, eller Postgres mot en in-memory-fejk (se
  `OrderServicesTest`s `InMemoryOrderRepository`), genom att skriva en ny adapter — domänen och use cases
  ändras inte, och behöver inte heller kompileras om i en annan modul.

Bakgrundsläsning, ungefär i den ordning det är till hjälp att läsa dem:

- Alistair Cockburn, [*Hexagonal Architecture*](https://alistair.cockburn.us/hexagonal-architecture/) — den
  ursprungliga texten om "ports and adapters" som gav mönstret dess namn.
- Robert C. Martin, [*The Clean Architecture*](https://blog.cleancoder.com/uncle-bob/2012/08/13/the-clean-architecture.html) —
  synsättet att "beroenden pekar bara inåt, mot affärsreglerna," vilket är vad de flesta menar med
  "clean architecture."
- Quarkus egen [*Getting Started*](https://quarkus.io/guides/getting-started)-guide är bra bakgrund för hur
  ramverket förväntar sig att CDI-beans och resurser kopplas ihop, vilket är exakt det detta skelett håller
  på armlängds avstånd från `domain`/`application`.

## Använda detta som en mall

Detta repo är tänkt att klonas och döpas om, inte forkas som det är. Två steg:

1. **Döp om Maven-koordinaterna och bas-paketet.** Kör `./init.sh <new-group-id> <new-artifact-prefix>`,
   t.ex. `./init.sh com.acme.shop shop`. Det skriver om groupId/paketet (`se.example.order`), prefixar
   modulernas artifactIds (`domain`, `application`, `adapter-in-rest`, `adapter-out-persistence`,
   `bootstrap`, `parent`) med ditt valda prefix (t.ex. `shop-domain`, `shop-application`, ...), och
   flyttar katalogerna `src/.../se/example/order` i enlighet med detta. Det rör inte
   `quarkus.application.name` — den lämnas som platshållaren `change-me` för dig att sätta för hand.
   Använd `--dry-run` först för att förhandsgranska. Commita din klon till git innan du kör det
   (`git init && git add -A && git commit -m init`) — det redigerar filer och flyttar kataloger på plats
   utan inbyggd ångra-funktion.
2. **Ersätt exempel-domänen `Order`.** Skriptet ovan rör bara koordinater/paket — det döper medvetet inte
   om affärslogiken för `Order`/`OrderLine`/`orders`, eftersom det är exemplet du ska ersätta med ditt eget
   aggregat, dina use cases, din REST-resurs, entitet och migrering. Använd den befintliga `Order`-skivan
   (en klass/test per modul) som mall för vilken form varje lager ska ha.

**Döpa om den lokala databasen.** `order_service` (används av `local-db`-profilen, se "Köra" nedan) är
hårdkodat i två filer: `bootstrap/src/main/docker/init-db.sql` (`create database order_service;` samt
grants) och `%local-db`-standardvärdet i `bootstrap/src/main/resources/application.properties`. Skicka ett
tredje argument till `init.sh` för att skriva om båda på en gång, t.ex.
`./init.sh com.acme.shop shop shop_service`; README-texten som nämner `order_service` lämnas för dig att
uppdatera för hand. Produktion hårdkodar aldrig ett databasnamn — den tar alltid hela
anslutningssträngen från miljövariabeln `DB_URL` — så detta spelar bara roll för lokal utveckling.

Om du hostar detta på GitHub kan du också markera repot som ett "Template repository" i Settings, så att
`git clone` ersätts av den gröna knappen "Use this template".

## Köra

Kräver JDK 21+, Maven 3.9+ och Docker eller Podman för Dev Services (PostgreSQL startar automatiskt i
dev/test).

```bash
mvn install                                  # bygg + alla tester
mvn -f bootstrap/pom.xml quarkus:dev         # dev-läge; live reload täcker även de andra modulerna
```

Som standard använder dev-läget Dev Services: en kortlivad PostgreSQL-container på en slumpmässig port,
som rensas vid varje omstart. För att istället peka dev-läget mot en beständig databas (t.ex. en
långlivad lokal Postgres som du själv kontrollerar), köres med profilen `local-db`:

```bash
mvn -f bootstrap/pom.xml quarkus:dev -Dquarkus.profile=local-db
```

Den ansluter till `jdbc:postgresql://localhost:5432/order_service`, där Liquibase-migreringarna och
appens körtidsfrågor autentiserar som två olika roller (se "Databasroller och scheman" nedan); åsidosätt
endera med miljövariablerna `DB_URL`, `DB_USERNAME`/`DB_PASSWORD` (app-rollen) och
`DB_MIGRATOR_USERNAME`/`DB_MIGRATOR_PASSWORD` (migrator-rollen). Starta en matchande container en gång,
bootstrappad med `bootstrap/src/main/docker/init-db.sql`:

Innan du kör detta: Docker (eller Podman) måste vara igång, och port 5432 måste vara fri — en
systeminstallerad Postgres eller en annan container som redan lyssnar där gör att detta misslyckas med
ett port-bind-fel, inte ett tydligt meddelande som pekar på orsaken.

```bash
docker run -d --name db -p 5432:5432 \
  -e POSTGRES_PASSWORD=postgres \
  -v db-data:/var/lib/postgresql \
  -v "$(pwd)/bootstrap/src/main/docker/init-db.sql:/docker-entrypoint-initdb.d/init-db.sql:ro" \
  postgres:18
```

`POSTGRES_PASSWORD` här är bara för avbildningens egen engångs-bootstrap-superanvändare — appen använder
den aldrig, eftersom `init-db.sql` skapar de riktiga rollerna nedan. Den namngivna volymen är det som gör
containerns data beständig över omstarter/återskapanden, inte bara över appens omstarter. Lösenorden
`init-db.sql` sätter för `migrator`/`app`/`readonly` är standardvärden i klartext avsedda enbart för denna
lokala container — återanvänd dem aldrig mot en riktig databas.

Verifiera att rollerna kom upp korrekt innan du litar på att appen kan ansluta:

```bash
docker exec -it -e PGPASSWORD=app db psql -U app -d order_service -c '\dn'   # app-rollen kan ansluta, ser public- och data-scheman
```

För att rensa den och börja helt om från början (nya roller, nytt schema, ingen data), kör
`bootstrap/src/main/docker/reset-local-db.sh` — det tar bort containern och volymen ovan och återskapar
båda med samma kommando.

```bash
curl -i -X POST localhost:8080/orders -H 'Content-Type: application/json' \
  -d '{"customerId":"c-1","lines":[{"productId":"p-1","quantity":2,"unitPrice":99.50}]}'
curl localhost:8080/orders/<id>
curl -X POST localhost:8080/orders/<id>/cancel
```

OpenAPI-dokument på `GET /q/openapi`; Swagger UI på `/q/swagger-ui` (endast dev/test som standard).

### Databasroller och scheman

Både `local-db` och produktion delar databasuppgifterna i två, istället för att ge den körande appen
DDL-rättigheter den aldrig behöver:

- **`migrator`** — endast DDL. Används uteslutande av Liquibase vid uppstart
  (`quarkus.liquibase.username`/`password`) för att skapa/ändra tabeller i `public` och vyer i `data`.
- **`app`** — endast DML (`SELECT`/`INSERT`/`UPDATE`/`DELETE`), används av Hibernate/Panache vid körning.
  Kan inte skapa eller ändra något.
- **`readonly`** — endast `SELECT` på `data`; aldrig direkt på `public`. För rapportering/BI/andra
  tjänster som ska se en stabil, redigerbar läsyta istället för den levande tabellstrukturen.

`bootstrap/src/main/docker/init-db.sql` provisionerar databasen, de tre rollerna och — avgörande —
`ALTER DEFAULT PRIVILEGES FOR ROLE migrator ...`: en engångspolicy som säger "vad den här rollen skapar
från nu och framåt blir automatiskt synligt för rätt roll." Tack vare det behöver Liquibase-changesets
aldrig egna `GRANT`-satser, oavsett hur många fler tabeller eller vyer som läggs till senare. Denna
bootstrap behöver bara köras en gång per databas, av den som provisionerar den (en DBA, Terraform, eller
`docker run` ovan för lokal utveckling) — Liquibase kan inte skapa sin egen inloggningsroll, så detta kan
inte vara ett changeset.

Ingenting i appens Dockerfiles, CI eller deploy-process kör `init-db.sql` automatiskt — det körs bara när
något explicit monterar det som ett Postgres-init-skript eller när en människa kör det för hand, så en
pod-/container-omstart i produktion kan inte utlösa det och kan inte röra redan populerad data. Om/när du
sätter upp en riktig produktions-Postgres, ta inte med dig bekvämligheten från lokal utveckling att
montera `init-db.sql` i en automatiserad pod-startväg mot en *beständig* volym på det sätt
`reset-local-db.sh` gör — den officiella Postgres-avbildningen kör bara `docker-entrypoint-initdb.d`-skript
vid första initieringen (tom `PGDATA`), och `CREATE DATABASE`/`CREATE ROLE` skulle helt enkelt misslyckas
istället för att ta bort något om de råkar köras igen, men behandla provisionering som ett engångssteg för
DBA/Terraform/IaC, inte som en del av appens deploy-livscykel.

Changesetet som skapar vyerna (`002-create-order-data-views.sql`) är taggat med Liquibase-kontexten
`persistent-db`, som bara är aktiverad för `local-db`/`prod` (`quarkus.liquibase.contexts`). Dev Services
kortlivade container har inget av detta — inga extra roller, inget `data`-schema — så `dev`/`test` sätter
sin egen icke-matchande kontext och det changesetet hoppas över där; inget annat ändras för standardflödet
i dev-läge/test.

Produktion: `java -jar bootstrap/target/quarkus-app/quarkus-run.jar` med `DB_URL`,
`DB_USERNAME`/`DB_PASSWORD` (app-rollen) och `DB_MIGRATOR_USERNAME`/`DB_MIGRATOR_PASSWORD`
(migrator-rollen) satta.

Containeravbildningar: `bootstrap/src/main/docker/` innehåller de vanliga Quarkus-filerna `Dockerfile.jvm`,
`Dockerfile.legacy-jar`, `Dockerfile.native` och `Dockerfile.native-micro` — varje fils rubrikkommentar har
motsvarande build/run-kommandon (t.ex. `docker build -f src/main/docker/Dockerfile.jvm -t
quarkus/order-bootstrap-jvm .` från `bootstrap/`, efter `mvn install`).

## CI/CD

`.gitlab-ci.yml` körs samma `mvn install` som används lokalt i dev (Dev Services/Testcontainers
inkluderat, via en `docker:dind`-tjänst — ingen separat CI-testprofil att hålla synkroniserad), och bygger
därefter på default-branchen `Dockerfile.jvm` och pushar den till projektets eget GitLab Container
Registry (`$CI_REGISTRY_IMAGE`, med GitLabs inbyggda registeruppgifter — ingen extra konfiguration behövs),
och triggar sedan ett nedströms Jenkins-jobb med image-taggen den precis pushade.

Konfigurera följande maskerade GitLab CI/CD-variabler (Settings → CI/CD → Variables) för att det sista
steget ska fungera:

- `JENKINS_URL` — bas-URL till Jenkins-instansen.
- `JENKINS_JOB` — namnet på jobbet som ska triggas.
- `JENKINS_TOKEN` — det jobbets remote-trigger-token.

`Deploy`-steget i `Jenkinsfile` är en avsiktlig platshållare — detta är ett mall-repo utan någon verklig
målmiljö definierad någonstans (inga k8s-manifest, inget docker-compose, ingen SSH-konfiguration). Ersätt
det med vad som faktiskt skeppar avbildningen i din miljö.

## Lägga till en ny REST-endpoint

Arbeta utifrån-och-in genom lagren för en ny endpoint:

1. **Port + use case** (`application`): lägg till eller utöka ett `port/in`-interface (t.ex.
   `PlaceOrderUseCase`) och implementera det som en package-private service under `service/`, annoterad
   med `@Transactional` om den skriver.
2. **REST-resurs** (`adapter-in-rest`): lägg till en metod i `OrderResource` (eller en ny
   JAX-RS-resursklass), plus request/response-DTO:er och en MapStruct-mappermetod, med den befintliga
   `OrderResource` som mall. Mappa eventuella nya domänexceptions i `OrderExceptionMappers`.
3. **Koppla ihop det och testa**: `mvn -f bootstrap/pom.xml quarkus:dev`, och anropa det sedan med `curl`
   eller via Swagger UI på `/q/swagger-ui`.

Om du inte har arbetat med Quarkus tidigare går dessa guider igenom mekaniken ovan mer på djupet:

- [Quarkus Getting Started](https://quarkus.io/guides/getting-started) — projektstruktur, dev-läge, den
  övergripande CDI-baserade programmeringsmodellen.
- [Writing JSON REST Services](https://quarkus.io/guides/rest-json) — JAX-RS-resurser som
  konsumerar/producerar JSON, vilket är vad `OrderResource` gör.
- [Quarkus REST](https://quarkus.io/guides/rest) — den fullständiga referensen för hantering av
  request/response, path- och query-parametrar, content negotiation, m.m.
- [Validation](https://quarkus.io/guides/validation) — Bean Validation (`@NotNull`, `@Valid`, ...) på
  request-DTO:er.
- [OpenAPI and Swagger UI](https://quarkus.io/guides/openapi-swaggerui) — hur dokumentet `/q/openapi` och
  endpointen `/q/swagger-ui` (redan aktiverad i detta projekt) genereras och anpassas.
- [Getting Started Testing](https://quarkus.io/guides/getting-started-testing) — `@QuarkusTest`,
  `@InjectMock` och `RestAssured`, som används i `OrderResourceTest` och `OrderApiTest`.

## Lägga till en schemaändring

1. Lägg till en ny `adapter-out-persistence/src/main/resources/db/changeLog/NNN-description.sql`
   (Liquibase formaterad SQL — `--liquibase formatted sql`-header, därefter `--changeset
   order:NNN-description`), med `001-create-orders.sql` som enkelt exempel.
2. Lägg till motsvarande rad `<include file="db/changeLog/NNN-description.sql"
   relativeToChangelogFile="false"/>` i `db.changelog-master.xml`.
3. **Håll koll på kontexten `persistent-db`.** Changesets körs överallt — inklusive Dev Services — som
   standard. Tagga ett changeset med `context:persistent-db` (se `002-create-order-data-views.sql`) bara
   om det beror på något som `init-db.sql` sätter upp som Dev Services inte har (just nu: schemat `data`
   och rollerna migrator/app/readonly). Gör du det tvärtom får du antingen Dev Services att gå sönder i
   tysthet, eller skeppar en schemaändring som aldrig når `local-db`/produktion.
4. Verifiera med `mvn install` (eller `mvn -pl bootstrap test -Dtest=OrderRepositoryAdapterTest`) — det är
   det som faktiskt kör ditt nya changeset mot en riktig (Dev Services) Postgres.

## Designbeslut värda att känna till

- **Bean discovery mellan moduler.** `application` och båda adaptrarna innehåller en tom
  `META-INF/beans.xml`, så att Quarkus indexerar dem. Utan den får du "Unsatisfied dependency".
  (`jandex-maven-plugin` eller `quarkus.index-dependency.*` är alternativ.)
- **CDI i application-lagret.** Det pragmatiska valet: endast Jakarta spec-API:er (`cdi-api`,
  `transaction-api`, scope `provided`), aldrig Quarkus. Use case-servicarna är package-private, så allt
  går genom portarna.
- **Transaktionsgräns = use case.** `@Transactional` sitter på servicarna. Repository-adaptern ansluter
  till transaktionen.
- **Domänmodell vs. persistensmodell.** `OrderEntity` lämnar aldrig adaptern. `Order` har inga settrar och
  återskapas med Lomboks `@Builder(builderMethodName = "reconstitute")`, som MapStruct använder
  automatiskt. `lombok-mapstruct-binding` i processor-sökvägen är det som gör att Lombok och MapStruct
  samarbetar.
- **Strikt mappning.** `-Amapstruct.unmappedTargetPolicy=ERROR`: ett nytt fält som inte mappas gör att
  bygget går sönder.
- **Tid.** `Clock` produceras i bootstrap och injiceras, så att use cases blir deterministiska i tester.

Listan ovan är beslut som denna mall tar för *vilket* aggregat du än sätter bakom den. Exempel-aggregatet
`Order` laddar specifikt sina `OrderLine`s som en `@ElementCollection(EAGER)` och sparar via `merge`, så
det laddas och lagras alltid i sin helhet — det är en egenskap hos just detta exempel, inte ett
föreskrivande val. Ditt eget aggregat kan mycket väl vilja ha lata collections, separata child-entiteter
eller partiella uppdateringar; välj det som passar dess egen form när du ersätter `Order`.

## Testpyramid

| Modul | Test | Behöver |
|---|---|---|
| domain | `OrderTest` | inget |
| application | `OrderServicesTest` med `InMemoryOrderRepository`-fejk | inget |
| adapter-out-persistence | `OrderEntityMapperTest` | inget |
| bootstrap | `OrderResourceTest` (`@InjectMock` på in-portar) | Docker |
| bootstrap | `OrderRepositoryAdapterTest` (riktig PostgreSQL) | Docker |
| bootstrap | `OrderApiTest` (end-to-end) | Docker |
| bootstrap | `ArchitectureTest` | inget |

## Naturliga nästa steg

- Optimistisk låsning: lägg till `version` på `Order` (och `@Version` på entiteten) så att samtidiga
  uppdateringar misslyckas på ett rent sätt.
- En utgående messaging-adapter (`OrderEventPublisher`-port + `adapter-out-messaging` med Kafka/AMQP),
  gärna med en outbox-tabell.
