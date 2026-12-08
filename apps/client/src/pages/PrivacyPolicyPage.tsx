import { Link } from 'react-router-dom'
import policy from './privacyPolicy.json'

export function PrivacyPolicyPage() {
  return <main className="policy-page">
    <Link to="/start">← На главную</Link>
    <article>
      <h1>Политика обработки персональных данных</h1>
      {policy.map((block, index) => {
        if (block.type === 'table' && block.rows) return <div className="policy-table-wrap" key={index}>
          <table><thead><tr>{block.rows[0].map((cell, cellIndex) => <th key={cellIndex} scope="col">{cell}</th>)}</tr></thead>
            <tbody>{block.rows.slice(1).map((row, rowIndex) => <tr key={rowIndex}>{row.map((cell, cellIndex) => <td key={cellIndex}>{cell}</td>)}</tr>)}</tbody></table>
        </div>
        if (!block.text || block.text === 'Политика обработки персональных данных') return null
        if (/^\d+\.\s/.test(block.text)) return <h2 key={index}>{block.text}</h2>
        return <p key={index}>{block.text}</p>
      })}
    </article>
  </main>
}
