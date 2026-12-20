// =====================================================================
// Частина 3. Запити
// =====================================================================

// ---------------------------------------------------------------------
// Базові запити
// ---------------------------------------------------------------------

// --- Запит 1. Фільми жанру «Thriller» із середнім рейтингом > 4.0 ----
// Очікується 52 фільми (перші — "Usual Suspects, The (1995)" і "Close Shave, A (1995)", обидва 4.52).
MATCH (:Genre {name: 'Thriller'})<-[:IN_GENRE]-(m:Movie)<-[r:RATED]-(:User)
WITH m, avg(r.rating) AS avgRating, count(r) AS ratingCount
WHERE avgRating > 4.0
RETURN m.title AS title,
       round(avgRating, 2) AS avgRating,
       ratingCount
ORDER BY avgRating DESC, ratingCount DESC;

// --- Запит 2. Користувачі, які поставили «5» більш ніж 50 фільмам ----
// Очікується 1390 користувачів (перший — userId 4277, 571 п'ятірка).
MATCH (u:User)-[r:RATED]->(:Movie)
WHERE r.rating = 5
WITH u, count(r) AS fiveCount
WHERE fiveCount > 50
RETURN u.userId AS userId, u.gender AS gender, u.age AS age, fiveCount
ORDER BY fiveCount DESC, userId;

// --- Запит 3. Фільми, які обидва користувачі оцінили на ≥ 4 ----------
// Очікується 6 фільмів для userId 1 і 2 (перший — "One Flew Over the Cuckoo's Nest (1975)", 5 і 5).
MATCH (u1:User {userId: 1})-[r1:RATED]->(m:Movie)<-[r2:RATED]-(u2:User {userId: 2})
WHERE r1.rating >= 4 AND r2.rating >= 4
RETURN m.title AS title,
       r1.rating AS user1Rating,
       r2.rating AS user2Rating
ORDER BY user1Rating + user2Rating DESC, title;

// --- Запит 4. Жанри зі стабільно високими оцінками -------------------
// Очікується 5 жанрів: Film-Noir 4.08, Documentary 3.93, War 3.89, Drama 3.77, Crime 3.71.
MATCH (g:Genre)<-[:IN_GENRE]-(:Movie)<-[r:RATED]-(:User)
WITH g,
     avg(r.rating)   AS avgRating,
     count(r)        AS ratingCount,
     stDev(r.rating) AS ratingStDev,
     sum(CASE WHEN r.rating >= 4 THEN 1 ELSE 0 END) AS highCount
WHERE avgRating >= 3.7 AND ratingCount >= 1000
RETURN g.name AS genre,
       round(avgRating, 2)                         AS avgRating,
       ratingCount,
       round(ratingStDev, 2)                       AS stDev,
       round(100.0 * highCount / ratingCount, 1)   AS highPct
ORDER BY avgRating DESC;

// --- Запит 5. «Користувачі зі схожими смаками також дивилися» --------
// Для userId 1: 50 найсхожіших користувачів -> їхні фільми з оцінкою ≥ 4,
// яких userId 1 ще не оцінював. Очікуваний топ: Shawshank Redemption,
// Silence of the Lambs, Raiders of the Lost Ark.
MATCH (target:User {userId: 1})-[r1:RATED]->(m:Movie)<-[r2:RATED]-(other:User)
WHERE r1.rating >= 4 AND r2.rating >= 4 AND other <> target
WITH target, other, count(m) AS common
ORDER BY common DESC, other.userId
LIMIT 50
MATCH (other)-[r:RATED]->(rec:Movie)
WHERE r.rating >= 4 AND NOT (target)-[:RATED]->(rec)
WITH rec,
     count(other)  AS recommenders,
     sum(common)   AS score,
     avg(r.rating) AS avgRating
RETURN rec.title AS title, recommenders, score, round(avgRating, 2) AS avgRating
ORDER BY score DESC, recommenders DESC, title
LIMIT 10;

// --- Запит 6. Найкоротший ланцюжок між двома користувачами -----------
// userId 98 і 665 не мають жодного спільного фільму, тому ланцюжок довший за 2.
// Очікується довжина 4: User 98 -> Movie <- User -> Movie <- User 665
// (конкретні проміжні вузли можуть відрізнятися: найкоротших шляхів багато).
MATCH (a:User {userId: 98}), (b:User {userId: 665})
MATCH p = shortestPath((a)-[:RATED*..10]-(b))
RETURN length(p) AS hops,
       [n IN nodes(p) |
          CASE WHEN n:User THEN 'User ' + n.userId ELSE n.title END] AS chain;
