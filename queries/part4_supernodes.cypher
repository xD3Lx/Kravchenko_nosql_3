// =====================================================================
// Частина 4. Виявлення супервузлів
// =====================================================================

// --- Крок 1.1. Розподіл ступенів вузлів за лейблами ------------------
// Очікується: User avg ≈ 166, max 2314; Movie avg ≈ 259, max 3430;
//             Genre avg 356, max 1603.
MATCH (n)
WITH labels(n)[0] AS label, COUNT { (n)--() } AS degree
RETURN label,
       count(*)                              AS nodes,
       round(avg(degree), 1)                 AS avgDegree,
       percentileDisc(degree, 0.5)           AS median,
       percentileDisc(degree, 0.99)          AS p99,
       max(degree)                           AS maxDegree
ORDER BY label;

// --- Крок 1.2. Вузли з аномально великою кількістю ребер -------------
// «Аномальний» = ступінь > середнє + 3σ для свого лейбла.
// Очікується 228 таких вузлів (143 User, 84 Movie, 1 Genre — Drama);
// топ: American Beauty (1999) 3430, Star Wars IV і V по 2995.
MATCH (n)
WITH n, labels(n)[0] AS label, COUNT { (n)--() } AS degree
WITH label, avg(degree) AS avgDeg, stDevP(degree) AS sd,
     collect({node: n, degree: degree}) AS items
UNWIND items AS it
WITH label, avgDeg, sd, it.node AS n, it.degree AS degree
WHERE degree > avgDeg + 3 * sd
RETURN label,
       coalesce(n.title, n.name, 'User ' + toString(n.userId)) AS node,
       degree,
       round(degree / avgDeg, 1) AS timesAvg
ORDER BY degree DESC
LIMIT 20;
