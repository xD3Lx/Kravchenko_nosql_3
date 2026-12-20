// =====================================================================
// Частина 2. Завантаження вузлів і ребер
// CSV лежать у ./import (змонтовано в контейнер як /import),
// тому в LOAD CSV вони доступні як file:///<ім'я>.csv
// Скрипт ідемпотентний: усі вузли та ребра створюються через MERGE,
// обмеження та індекси — через IF NOT EXISTS.
// =====================================================================

// --- Запит 1. Обмеження унікальності ---------------------------------
CREATE CONSTRAINT movie_id IF NOT EXISTS
FOR (m:Movie) REQUIRE m.movieId IS UNIQUE;

CREATE CONSTRAINT user_id IF NOT EXISTS
FOR (u:User) REQUIRE u.userId IS UNIQUE;

CREATE CONSTRAINT genre_name IF NOT EXISTS
FOR (g:Genre) REQUIRE g.name IS UNIQUE;

// --- Запит 2. Додатковий індекс для пошуку фільму за назвою ----------
CREATE INDEX movie_title IF NOT EXISTS
FOR (m:Movie) ON (m.title);

// Індекси будуються у фоні. Чекаємо, поки всі стануть ONLINE,
// щоб наступні MERGE вже користувалися ними (таймаут 300 с).
CALL db.awaitIndexes(300);

// --- Запит 3. Вузли Movie ---------------------------------------------
// title зберігаємо як у датасеті ("Toy Story (1995)"),
// рік окремо витягуємо з останніх дужок у назві.
LOAD CSV WITH HEADERS FROM 'file:///movies.csv' AS row
MERGE (m:Movie {movieId: toInteger(row.movieId)})
SET m.title = row.title,
    m.year  = toInteger(substring(trim(row.title), size(trim(row.title)) - 5, 4));

// --- Запит 4. Вузли Genre ---------------------------------------------
// Жанри лежать у movies.csv рядком "Animation|Children's|Comedy".
// Розбиваємо, прибираємо дублікати і створюємо по одному вузлу на жанр.
LOAD CSV WITH HEADERS FROM 'file:///movies.csv' AS row
UNWIND split(row.genres, '|') AS genre
WITH DISTINCT trim(genre) AS name
WHERE name <> ''
MERGE (:Genre {name: name});

// --- Запит 5. Вузли User ----------------------------------------------
LOAD CSV WITH HEADERS FROM 'file:///users.csv' AS row
MERGE (u:User {userId: toInteger(row.userId)})
SET u.gender     = row.gender,
    u.age        = toInteger(row.age),
    u.occupation = toInteger(row.occupation);

// --- Запит 6. Перевірка: кількість вузлів за лейблами -----------------
// Очікується: Genre 18, Movie 3883, User 6040
MATCH (n)
RETURN labels(n)[0] AS label, count(*) AS cnt
ORDER BY label;

// --- Запит 7. Індекси перед завантаженням ребер ----------------------
// Ребра (RATED, IN_GENRE) завантажуються ПІСЛЯ цього блоку.
// Кожен рядок ratings.csv робить MATCH (:User {userId}) і MATCH (:Movie {movieId}),
// тому індекси на userId/movieId (створені обмеженнями в запиті 1)
// мають існувати й бути ONLINE ще до першого ребра.
SHOW INDEXES
YIELD name, type, labelsOrTypes, properties, state, owningConstraint
WHERE type = 'RANGE'
RETURN name, labelsOrTypes, properties, state, owningConstraint
ORDER BY name;

CALL db.awaitIndexes(300);

// =====================================================================
// Завантаження ребер
// =====================================================================

// --- Запит 8. Ребра IN_GENRE (Movie -> Genre) ------------------------
// ~6 400 ребер — це мало, вміщається в одну транзакцію.
LOAD CSV WITH HEADERS FROM 'file:///movies.csv' AS row
MATCH (m:Movie {movieId: toInteger(row.movieId)})
UNWIND split(row.genres, '|') AS genre
WITH m, trim(genre) AS name
WHERE name <> ''
MATCH (g:Genre {name: name})
MERGE (m)-[:IN_GENRE]->(g);

// --- Запит 9. Ребра RATED (User -> Movie) батчами -------------------
// ~1 000 000 ребер: однією транзакцією не можна (таймаут / брак пам'яті),
// тому apoc.periodic.iterate комітить кожні 10 000 рядків окремо.
CALL apoc.periodic.iterate(
  "LOAD CSV WITH HEADERS FROM 'file:///ratings.csv' AS row RETURN row",
  "MATCH (u:User  {userId:  toInteger(row.userId)})
   MATCH (m:Movie {movieId: toInteger(row.movieId)})
   MERGE (u)-[r:RATED]->(m)
   SET r.rating    = toInteger(row.rating),
       r.timestamp = toInteger(row.timestamp)",
  {batchSize: 10000, parallel: false}
)
YIELD batches, total, committedOperations, failedOperations, failedBatches, errorMessages, timeTaken
RETURN batches, total, committedOperations, failedOperations, failedBatches, errorMessages, timeTaken;

// --- Запит 10. Перевірка: кількість ребер за типами ------------------
// Очікується: IN_GENRE 6408, RATED 1000209
MATCH ()-[r]->()
RETURN type(r) AS type, count(*) AS cnt
ORDER BY type;
