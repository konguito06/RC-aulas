#set document(title: "RC Lab 2 – Aplicação de download e configuração de uma rede", author: ("Luís Kong", "André Pereira"))
#set page(paper: "a4", margin: (x: 2cm, top: 1.7cm, bottom: 1.7cm), numbering: "1", number-align: right)
#set text(font: "Times New Roman", size: 11pt, lang: "pt", region: "pt")
#set par(justify: true, leading: 0.5em, spacing: 0.75em)
#show raw: set text(font: "Courier New", size: 9.5pt)
#show raw.where(block: true): it => block(fill: luma(244), inset: 5pt, width: 100%, breakable: true, text(size: 9.5pt, it))
#set heading(numbering: "1.1")
#show heading: set text(size: 11.5pt)
#show heading.where(level: 1): set text(size: 13pt)
#show heading: set block(above: 0.95em, below: 0.5em)
#set figure(gap: 0.45em)
#show figure: set block(above: 0.8em, below: 0.8em)
#show figure.where(kind: table): set figure.caption(position: top)
#show figure.caption: set par(leading: 0.4em)
#set table(inset: (x: 4pt, y: 2.3pt), stroke: none, align: left)
#show table: set text(size: 11pt)
#show table: set par(justify: false, leading: 0.4em)
#show table.cell.where(y: 0): strong
#show table: it => block(stroke: (top: 0.8pt, bottom: 0.8pt), it)
#set enum(spacing: 0.4em)
#let hl = table.hline(y: 1, stroke: 0.5pt)
#let q(t) = [#strong(t) ]
#let obj = strong[Objetivo: ]
#let cmd = strong[Configuração: ]
#let col(m) = raw(m)

#align(center)[
  #text(size: 16pt, weight: "bold")[Lab 2: Aplicação de download e configuração de uma rede]
  #v(-0.3em)
  Luís Kong (up202409115) · André Pereira (up202405143) \
  Redes de Computadores, Lab 2 · L.EIC, FEUP, 2026/2027 · 3LEIC15 · Bancada 11
]

*Resumo.* Desenvolvemos em C um cliente FTP em modo passivo e montámos uma rede com duas sub-redes, um router Linux e um router MikroTik com NAT. O cliente transferiu ficheiros até 6,5 GB e passou 27 testes automáticos, sem erros de memória. As capturas mostram o ARP limitado a cada ligação, o encaminhamento, um redirect ICMP e o efeito do NAT. No TCP observámos o _slow start_ (10, 20 e 40 segmentos) e a partilha de capacidade. Com duas transferências ao mesmo tempo, o débito do tux113 desceu de 529 para 318~Mbit/s e a sua taxa de perdas passou de 0,04% para 0,10%.

= Introdução
Neste trabalho descarregámos ficheiros com um programa nosso, através de uma rede que também montámos. A Parte 1 descreve o programa, um cliente FTP [1] que recebe um URL [2]. A Parte 2 responde às perguntas das seis experiências do guião [3], que começam com dois computadores ligados e acabam em duas transferências simultâneas pelo router com NAT. As tramas citadas são das nossas capturas e o Anexo B tem excertos.

= Parte 1: Aplicação de download
== Arquitetura
O programa tem 533 linhas de C e três módulos. `url.c` interpreta o URL, que tem a forma indicada no guião e uma porta opcional (`<host>:<port>`), usa `anonymous` por omissão, descodifica `%XX` e rejeita CR e LF, que permitiriam injetar comandos FTP. `ftp.c` resolve o nome com `gethostbyname`, abre as ligações TCP e troca comandos e respostas. `main.c` chama estas funções pela ordem da @fases.

#figure(image("fig/sessao.svg", width: 100%), caption: [Uma sessão real da aplicação no tux113: pedidos e respostas em cada ligação, com tramas e instante de início.]) <fases>

Se um passo falhar, o programa escreve o nome da fase, fecha o que abriu, apaga o ficheiro parcial e devolve 1. Um download só é aceite se o servidor confirmar com 226 e se os bytes recebidos coincidirem com o valor de `SIZE`. Não basta a ligação de dados fechar, porque um ficheiro cortado a meio termina da mesma maneira. As respostas de controlo são lidas linha a linha, com um `FILE*` sobre o socket, e por isso não faz diferença que o TCP as divida em vários segmentos. Se o servidor não responder, a leitura termina ao fim de 15 s.

== Testes
Um programa de teste em Python faz de servidor FTP em 127.0.0.1 e provoca 27 situações: 9 em que o ficheiro tem de chegar intacto e 18 em que o programa tem de falhar na fase certa sem deixar ficheiros (Anexo B). Todas deram o resultado esperado na versão normal, com AddressSanitizer e UBSan e sob Valgrind 3.24, sem erros nem fugas de memória.

Testámos também com um servidor público, `ftp.gnu.org`, num computador pessoal. O servidor aceitou o USER sem pedir palavra-passe e respondeu com um 230 de várias linhas, dois casos que o programa já previa. O ficheiro `hello-2.12.tar.gz` chegou com os 1 017 723 bytes anunciados e com o mesmo SHA-256 da cópia obtida com o `curl`.

== Download bem-sucedido
Do servidor do laboratório, `ftp.netlab.fe.up.pt`, descarregámos no tux113 o ficheiro `ubuntu-24.04.2-desktop-amd64.iso`, com 786 432 bytes. A @ftp mostra o diálogo de controlo. O 227 indica `(172,16,1,10,130,3)`, ou seja, a porta 130×256+3 = 33283. A sessão completa durou 30 ms. A palavra-passe (trama 15) circula em claro, porque o FTP não cifra os dados. A @app mostra outra execução, com o tamanho confirmado por `SIZE`.

#figure(placement: top, image("fig/ftp_wireshark.png", width: 100%), caption: [Wireshark no tux113, filtro `ftp`: todos os comandos e respostas da sessão.]) <ftp>
#figure(placement: top, image("fig/app.png", width: 66%), caption: [Saída da aplicação no tux113 (`>` enviado, `<` recebido).]) <app>

= Parte 2: Configuração e análise da rede
A @topo mostra a rede final, com as duas bridges no switch e as máquinas ligadas a cada uma. Os tux têm ainda a interface `if_mng` na rede de gestão 10.227.20.0/24, por onde sai a rota predefinida.

#figure(image("fig/rede.svg", width: 100%), caption: [Rede final da bancada 11. Junto a cada ligação estão a porta do switch e o fim do endereço IP.]) <topo>

== Experiência 1: Configurar uma rede IP
#obj Ligar tux113 e tux114 pelo switch na rede 172.16.110.0/24 e observar como um _host_ descobre o MAC de outro. #cmd `ifconfig if_e1 172.16.110.1/24` no tux113 e `172.16.110.254/24` no tux114; `route -n`, `arp -a`, `arp -d 172.16.110.254` e `ping` no tux113. O ping teve 0% de perdas e RTT médio de 0,255 ms.

#q[O que são os pacotes ARP e para que servem?] O ARP [4] traduz um endereço IPv4 da mesma rede no MAC necessário para lhe entregar uma trama. O resultado fica em cache, e por isso só há uma troca antes dos cinco pings.

#q[Que endereços MAC e IP têm e porquê?] Na trama 3, «Who has 172.16.110.254? Tell 172.16.110.1» sai de …3c:7b para ff:ff:ff:ff:ff:ff. O tux113 ainda não sabe o MAC do tux114, por isso pergunta a todos e deixa esse campo a zeros. Na trama 4, o tux114 responde só a …3c:7b que 172.16.110.254 está em …3c:96.

#q[Que pacotes gera o ping e com que endereços?] Pedidos ICMP Echo (tipo 8), cada um com a sua resposta (tipo 0) [5]. Como os dois estão na mesma rede, o MAC e o IP de destino pertencem à mesma máquina, o tux114. Na resposta, origem e destino trocam. A trama 5 vai de …3c:7b (172.16.110.1) para …3c:96 (172.16.110.254) e a 6 faz o inverso.

#q[Como distinguir ARP, IP e ICMP?] Pelo EtherType: 0x0806 é ARP e 0x0800 é IPv4. Em IPv4, o campo Protocol vale 1 para ICMP (6 para TCP, 17 para UDP).

#q[Como saber o comprimento de uma trama?] O cabeçalho Ethernet II não tem esse campo. A placa mede o comprimento e o Wireshark mostra-o. Em IPv4 calcula-se com o Total Length: 84 + 14 bytes de cabeçalho = 98 no ping. O ARP tem 42 bytes à saída, antes do enchimento, e 60 à chegada (sem FCS).

#q[O que é a interface de loopback e porque é importante?] É uma interface virtual (`lo`, 127.0.0.1/8) que devolve o tráfego à própria máquina. Com ela, processos locais comunicam por TCP/IP sem placa nem cabo, como nos testes da Parte 1.

== Experiência 2: Duas bridges no switch
#obj Juntar o tux112 (172.16.111.1) e dividir o switch em duas redes de nível 2, para ver até onde chega uma difusão.

#q[Como configurar a bridge110?] Cria-se a bridge, retiram-se as portas da predefinida, porque cada porta só pertence a uma, e juntam-se à nova: `/interface bridge add name=bridge110`, `/interface bridge port remove [find interface=ether3]` e `/interface bridge port add bridge=bridge110 interface=ether3`. Faz-se o mesmo para ether4. A bridge111 recebeu ether2. Confirma-se com `/interface bridge port print brief`.

#q[Quantos domínios de broadcast há? Como se conclui dos registos?] Dois, um por bridge usada. Com `ping -b 172.16.110.255` no tux113, o tux114 recebeu os 5 pedidos e respondeu a todos, mas a captura simultânea do tux112 não tem um único pacote ICMP. Com `ping -b 172.16.111.255` no tux112, que está sozinho na bridge111, só a própria máquina respondeu e a captura do tux114 não registou ICMP. (A captura do tux113 para este segundo caso é de uma execução anterior e também não tem ICMP.) A difusão não sai da bridge onde é enviada. O ping _unicast_ do tux113 para 172.16.111.1 também falhou: o tux113 não tinha rota para essa rede, e o pedido saiu pela rota predefinida e foi recusado na rede de gestão («Packet filtered»).

== Experiência 3: Router em Linux
#obj Ligar o tux114 também à bridge111 (`if_e2`) e usá-lo como router entre as duas redes. #cmd No tux114: `ifconfig if_e2 172.16.111.253/24`, `sysctl net.ipv4.ip_forward=1`, `sysctl net.ipv4.icmp_echo_ignore_broadcasts=0`, `iptables -P FORWARD ACCEPT` e `iptables -F FORWARD`. No tux113: `route add -net 172.16.111.0/24 gw 172.16.110.254`; no tux112: `route add -net 172.16.110.0/24 gw 172.16.111.253`. O tux113 passou a alcançar todas as interfaces.

#q[Que rotas há nos tux e o que significam?] As redes ligadas diretamente têm gateway 0.0.0.0, o que significa entrega direta ao destino. O tux113 e o tux112 têm mais uma rota, para a rede do outro através do tux114. Este não precisa de rotas novas, porque está ligado às duas redes. Há ainda a rota predefinida, pela rede de gestão.

#q[Que informação tem uma entrada da tabela?] Rede de destino e máscara (ganha o prefixo mais longo), gateway, flags (U ativa, G usa gateway), métrica, contadores Ref e Use e interface de saída.

#q[Que mensagens ARP se observam e porquê?] Com as tabelas limpas, há uma troca em cada lado do tux114. Em `if_e1` (tramas 1–2) o tux113 pergunta por 172.16.110.254, e não pelo tux112, porque a rota indica o tux114 como próximo salto. Em `if_e2` (tramas 1–2) é o tux114 que pergunta por 172.16.111.1, com o MAC …2d:dc, e o tux112 responde com …17:51. O ARP só funciona dentro de cada rede.

#q[Que pacotes ICMP se observam, com que endereços e porquê?] Só Echo Request e Reply, cinco de cada em cada interface e com o mesmo identificador (0x06ae). São os mesmos pacotes antes e depois do encaminhamento. Os IP mantêm-se, porque identificam a origem e o destino finais; os MAC mudam, porque só valem dentro de cada rede. O TTL desce 1 no router, como mostra a @fwd.

#figure(table(columns: 5, hl,
  [Captura], [Pacote], [MAC origem → destino], [IP origem → destino], [TTL],
  [if_e1, n.º 3], [Request], […3c:7b (tux113) → …3c:96 (tux114)], [172.16.110.1 → 172.16.111.1], [64],
  [if_e2, n.º 3], [Request], […2d:dc (tux114) → …17:51 (tux112)], [172.16.110.1 → 172.16.111.1], [63],
  [if_e2, n.º 4], [Reply], […17:51 (tux112) → …2d:dc (tux114)], [172.16.111.1 → 172.16.110.1], [64],
  [if_e1, n.º 4], [Reply], […3c:96 (tux114) → …3c:7b (tux113)], [172.16.111.1 → 172.16.110.1], [63],
), caption: [O mesmo ping (seq 1) capturado nas duas interfaces do tux114.]) <fwd>

== Experiência 4: Router comercial e NAT
#obj Ligar a bancada à rede do laboratório pelo RC e estudar rotas estáticas, redirects e NAT. O RC foi reposto sem configuração predefinida e recebeu os endereços com `/ip address add`. Juntámos rotas para 172.16.1.0/24, no tux113 via tux114 e nos outros via RC. O tux113 alcançou todas as interfaces. O TTL das respostas foi 64 nas duas do tux114 e 63 no tux112 e nas duas do RC, que estão um router mais longe.

#par(justify: false)[#q[Como configurar uma rota estática num router comercial?] Com o destino e o próximo salto: `/ip route add dst-address=172.16.110.0/24 gateway=172.16.111.253`. A rota predefinida usa `dst-address=0.0.0.0/0` e `gateway=172.16.1.254`. Verifica-se com `/ip route print`.]

#q[Que caminhos seguem os pacotes, com e sem redirect, e porquê?] No tux112 trocámos a rota para 172.16.110.0/24 do tux114 para o RC e fizemos ping ao tux113 (@redir).

#figure(table(columns: (auto, 1fr, 1.15fr), hl,
  [Situação no tux112], [Caminho dos pedidos], [Prova],
  [Redirects recusados], [tux112 → RC → tux114 → tux113], [5 pedidos para o MAC do RC; 4 redirects ignorados (tramas 9, 12, 16, 19); traceroute com 3 saltos],
  [Redirects aceites], [seq 1 e 2 pelo RC; seq 3 a 8 diretos ao tux114], [Redirect na trama 6; MAC de destino muda de …24:07 para …2d:dc na trama 9; traceroute com 2 saltos],
  [Rota pelo tux114], [tux112 → tux114 → tux113], [traceroute com 2 saltos],
), caption: [Caminho entre tux112 e tux113 nas três situações.]) <redir>

O RC envia o redirect («Redirect for host», novo gateway 172.16.111.253) porque teria de reencaminhar o pacote pela interface por onde ele entrou, o que indica que há um router melhor na rede do emissor. Quando o tux112 aceita o redirect, cria uma entrada temporária e não altera a tabela: `ip route get` mostrou `via 172.16.111.253 … <redirected>`. As respostas vêm sempre do MAC do tux114, porque o tux113 e o tux114 têm as suas próprias rotas e não passam pelo RC.

#par(justify: false)[#q[Como configurar NAT num router comercial?] Com uma regra na saída para o laboratório: `/ip firewall nat add chain=srcnat action=masquerade out-interface=ether1`. Os comandos `/ip firewall nat disable 0` e `enable 0` desligam e ligam a regra.]

#q[O que faz o NAT?] Nos pacotes que saem por ether1, o RC troca o IP de origem privado pelo seu (172.16.1.119) e regista a correspondência, com a porta TCP/UDP ou o identificador ICMP, para fazer a troca inversa nas respostas [6]. Assim, várias máquinas usam um só endereço no exterior.

#q[O que acontece quando o tux113 faz ping ao servidor FTP sem NAT? Porquê?] Com NAT, os 5 pedidos tiveram resposta, com TTL 62 (dois routers). Sem NAT perderam-se todos, apesar de os pedidos saírem para o RC: a captura em `if_e2` do tux114 mostra os 5 a seguir para o MAC do RC com origem 172.16.110.1. Não capturámos do lado do servidor, mas a explicação mais provável é faltar-lhe uma rota de volta para 172.16.110.0/24. Com NAT, o servidor responde a 172.16.1.119, que está na sua própria rede.

== Experiência 5: DNS
#obj Usar nomes em vez de endereços na rede da Experiência 4. O servidor DNS é o 10.227.20.3 (`services.netlab.fe.up.pt`).

#q[Como configurar o DNS num _host_?] Com a linha `nameserver 10.227.20.3` em `/etc/resolv.conf`, nos três tux. O ficheiro original era uma ligação simbólica para o do `systemd-resolved` e foi substituído.

#q[Que pacotes troca o DNS e que informação transportam?] Pares de consulta e resposta sobre UDP, porta 53 [7]. A consulta leva um identificador, que a resposta repete, e a pergunta (nome e tipo). A resposta acrescenta registos com valor e TTL, o tempo que podem ficar em cache. Observámos três casos:

- _Nome do laboratório_ (tramas 3–6). À pergunta A por `ftp.netlab.fe.up.pt`, com o ID 0xd7e4, o servidor responde 172.16.1.10 com TTL de 604800 s. A resposta é autoritativa (flag AA), porque o servidor gere essa zona. À pergunta AAAA responde só com o registo SOA, porque o nome existe mas não tem IPv6.
- _Nome novo na Internet_ (33–34 e 42–45). `google.com` devolve 6 endereços com TTL de 293 s e `www.youtube.com` 8 IPv4 e 8 IPv6. Estas respostas não são autoritativas, porque o servidor foi obtê-las a outros (recursão).
- _Consulta inversa_ (9–12). O ping pergunta que nome tem 172.16.1.10 (PTR) e recebe «Server failure» duas vezes, o que não afeta os pings.

O primeiro Echo Request (trama 7) só sai depois da resposta A, porque antes disso o tux113 não sabe o IP de destino.

== Experiência 6: Ligações TCP
#obj Na rede completa, observar as ligações TCP da nossa aplicação e o efeito de duas transferências simultâneas. Usámos a transferência da secção 2.3 e a de `pub/ubuntu-26.04-desktop-amd64.iso` (6 518 974 464 bytes), iniciada no tux113 e, 35 s depois, no tux112. A do tux112 terminou com sucesso e a do tux113 foi interrompida ao fim de 92 s, antes de acabar. #cmd `make` e `./bin/download ftp://ftp.netlab.fe.up.pt/pub/ubuntu-26.04-desktop-amd64.iso`, com o Wireshark a capturar em `if_e1` dos dois tux.

#q[Quantas ligações TCP abre a aplicação? Em qual vai a informação de controlo?] Duas (@synfin): a de controlo, da porta 57090 para a 21, com os comandos e respostas FTP, e a de dados, da 50074 para a 33283 anunciada no 227, só com o ficheiro.

#figure(image("fig/syn_fin.png", width: 100%), caption: [Abertura e fecho das duas ligações (filtro SYN ou FIN).]) <synfin>

#q[Quais são as fases de uma ligação TCP?] _Estabelecimento_, com SYN, SYN-ACK e ACK (tramas 7–9 e 23–25), onde se trocam os números de sequência iniciais e as opções MSS 1460, SACK e escala de janela. _Transferência_ de dados. _Terminação_, com um FIN confirmado em cada sentido. O servidor fecha primeiro a de dados, no fim do ficheiro (trama 127). A de controlo fecha depois do 221 (135–137).

#q[Como funciona o ARQ do TCP? Que campos são relevantes e o que se vê nos registos?] O recetor indica até que byte recebeu tudo e o emissor repete o que falta. Cada byte é numerado (Sequence Number) e o ACK, cumulativo, indica o próximo esperado (Acknowledgment Number) [8]. A retransmissão acontece por _timeout_ ou, mais cedo, após três ACK duplicados. São também relevantes a flag ACK, a Window e as opções Timestamps e SACK. O SACK indica o que já chegou depois da falha, e assim o emissor não reenvia dados já entregues [9].

A @loss mostra a primeira perda no tux113. A trama 98 traz o byte 514041 quando se esperava o 512593. A partir daí, cada chegada gera um ACK 512593 repetido, com blocos SACK (99, 101, 103, …). A trama 115 repete só os 1448 bytes em falta e o ACK avança.

#figure(image("fig/loss.svg", width: 94%), caption: [Primeira perda no tux113, na transferência de 6,5 GB (tramas 93–125).]) <loss>

A retransmissão chega 1,7 ms depois do terceiro duplicado, cerca de um RTT. Medido pelos Timestamps, o RTT mediano sob carga é 1,8 ms, contra 0,4 ms no estabelecimento. No total, contámos 2057 tramas a preencher falhas no tux113 e 2638 no tux112.

#q[Como funciona o controlo de congestão? Que campos são relevantes?] O emissor mantém uma janela de congestão (cwnd). Os dados em trânsito nunca passam o mínimo entre a cwnd e a janela do recetor, anunciada no campo Window [10]. Em _slow start_ a cwnd duplica a cada RTT e em _congestion avoidance_ cresce devagar. Uma perda detetada por ACK duplicados reduz a cwnd, e um _timeout_ obriga a recomeçar em _slow start_. A cwnd não vai no cabeçalho: deduz-se de Seq, ACK, SACK e do ritmo dos dados.

#q[Como evoluiu o débito? É coerente com o mecanismo?] É coerente, dentro do que se vê numa captura feita no recetor:
- _Arranque._ Na transferência pequena chegam 10 segmentos (tramas 28–30), depois 20 (32–36) e depois 40 (38–44), tudo em 2 ms. É a duplicação do _slow start_, a partir da janela inicial de 10 [11].
- _Regime estável._ Sozinho, o tux113 mantém 529~Mbit/s (@thr). A janela do recetor não é o limite, porque a esse débito e com 1,8 ms de RTT há cerca de 120 kB em trânsito, e o tux113 anunciava 1,1 MB.
- _Paragem de 1,9 s, perto dos 34 s._ Deve-se ao controlo de fluxo. O tux113 anunciou janela zero (trama 237978), o servidor sondou-o (237979 e 237981) e recomeçou quando a janela abriu (237983). A aplicação deixou de ler o socket, talvez à espera do disco, o que as capturas não permitem confirmar.

#q[O débito é perturbado por uma segunda ligação? Como?] Sim. Enquanto as duas estiveram ativas, o débito do tux113 desceu 40%. Quando o tux113 parou, o tux112 subiu de 521 para 930~Mbit/s, perto do máximo de TCP em Gigabit Ethernet, cerca de 940 (@fases6).

#figure(placement: auto, table(columns: 6, align: (left, right, right, right, right, right), hl,
  [Fase], [Duração], [tux113 (Mbit/s)], [tux112 (Mbit/s)], [Perdas tux113], [Perdas tux112],
  [Só tux113], [35,4 s], [529], [–], [0,041%], [–],
  [Os dois], [56,2 s], [318], [521], [0,101%], [0,110%],
  [Só tux112], [24,6 s], [–], [930], [–], [0,028%],
), caption: [Débito médio de dados TCP (sem a pausa de 1,9 s) e fração de segmentos retransmitidos.]) <fases6>
#figure(placement: auto, image("fig/thr.svg", width: 86%), caption: [Em cima, débito no I/O Graphs do Wireshark (com cabeçalhos; etiquetas nossas). Em baixo, retransmissões por segundo contadas nas capturas (médias de 2 s).]) <thr>

Numa execução anterior, em que os dois pararam quase ao mesmo tempo, os valores foram semelhantes: o tux113 desceu de 531 para 317~Mbit/s, com o tux112 a 528.

As ligações partilham o RC, a ligação entre o RC e o switch, a rede do laboratório e o servidor. As perdas são coerentes com o controlo de congestão: a taxa do tux113 mais do que duplica quando a segunda ligação aparece e a do tux112 cai para um quarto quando fica sozinho. Em cada ligação, o servidor ajusta o ritmo às perdas que deteta.

A divisão não foi igual, e sozinho o tux113 também não passou de 529~Mbit/s, com o mesmo servidor e o mesmo RC que deram 930 ao tux112. Só o caminho do tux113 passa pelo tux114, pelo que o limite estará provavelmente nesse troço, que não medimos.

= Conclusões
O tux113 descarregou ficheiros com o nosso cliente atravessando dois routers, e o tux112 recebeu por inteiro uma imagem de 6,5 GB. Na última experiência, o débito do tux113 caiu duas vezes por razões diferentes: primeiro pela janela zero que o próprio tux113 anunciou, depois pela transferência do tux112. No gráfico do débito as duas são só quedas, e para as distinguir foi preciso ver a janela anunciada e as retransmissões.

As capturas dos dois lados do tux114 foram as mais úteis na Parte 2, por mostrarem o mesmo pacote antes e depois do router. Faltou-nos capturar junto do servidor, para confirmar a causa da falha sem NAT, e medir o troço que passa pelo tux114, para perceber por que razão o tux113 ficou pelos 529~Mbit/s.

#heading(numbering: none)[Referências]
#[
+ J. Postel, J. Reynolds, _File Transfer Protocol_, RFC 959, 1985.
+ T. Berners-Lee et al., _Uniform Resource Locators_, RFC 1738, 1994.
+ M. Ricardo, F. B. Teixeira, E. N. Almeida, _Lab 2 – Computer Networks_, guião v7.2, FEUP.
+ D. Plummer, _An Ethernet Address Resolution Protocol_, RFC 826, 1982.
+ J. Postel, _Internet Control Message Protocol_, RFC 792, 1981.
+ P. Srisuresh, K. Egevang, _Traditional IP Network Address Translator_, RFC 3022, 2001.
+ P. Mockapetris, _Domain Names – Implementation and Specification_, RFC 1035, 1987.
+ W. Eddy (ed.), _Transmission Control Protocol_, RFC 9293, 2022.
+ M. Mathis et al., _TCP Selective Acknowledgment Options_, RFC 2018, 1996.
+ M. Allman, V. Paxson, E. Blanton, _TCP Congestion Control_, RFC 5681, 2009.
+ J. Chu et al., _Increasing TCP's Initial Window_, RFC 6928, 2013.
]

#set heading(numbering: none)
#show figure: set block(breakable: true)
#pagebreak(weak: true)
= Anexo A: Comandos por máquina
Os comandos do switch, do RC e do router Linux vêm dos registos. Os restantes `ifconfig` e `route` são os equivalentes às tabelas registadas.
```
# tux113
ifconfig if_e1 172.16.110.1/24
route add -net 172.16.111.0/24 gw 172.16.110.254      # Exp. 3
route add -net 172.16.1.0/24 gw 172.16.110.254        # Exp. 4
make; ./bin/download ftp://ftp.netlab.fe.up.pt/pub/ubuntu-26.04-desktop-amd64.iso

# tux112
ifconfig if_e1 172.16.111.1/24
route add -net 172.16.110.0/24 gw 172.16.111.253      # Exp. 3
route add -net 172.16.1.0/24 gw 172.16.111.254        # Exp. 4
sysctl net.ipv4.conf.if_e1.accept_redirects=0         # =1 para aceitar
sysctl net.ipv4.conf.all.accept_redirects=0
route del -net 172.16.110.0/24 gw 172.16.111.253      # desvio pelo RC
route add -net 172.16.110.0/24 gw 172.16.111.254

# tux114
ifconfig if_e1 172.16.110.254/24
ip addr flush dev if_e2; ifconfig if_e2 up            # Exp. 3
ifconfig if_e2 172.16.111.253/24
sysctl net.ipv4.ip_forward=1
sysctl net.ipv4.icmp_echo_ignore_broadcasts=0
iptables -P FORWARD ACCEPT; iptables -F FORWARD
route add -net 172.16.1.0/24 gw 172.16.111.254        # Exp. 4

# três tux (Exp. 5)
echo "nameserver 10.227.20.3" > /etc/resolv.conf

# switch
/system reset-configuration
/interface bridge add name=bridge110
/interface bridge add name=bridge111
/interface bridge port remove [find interface=etherN]        # N = 2 a 6
/interface bridge port add bridge=bridge110 interface=ether3 # e ether4
/interface bridge port add bridge=bridge111 interface=ether2 # e ether5, ether6

# RC
/system reset-configuration no-defaults=yes skip-backup=yes
/ip address add address=172.16.1.119/24 interface=ether1
/ip address add address=172.16.111.254/24 interface=ether2
/ip route add dst-address=0.0.0.0/0 gateway=172.16.1.254
/ip route add dst-address=172.16.110.0/24 gateway=172.16.111.253
/ip firewall nat add chain=srcnat action=masquerade out-interface=ether1
/ip firewall nat disable 0                                   # e enable 0
```

= Anexo B: Testes e excertos dos registos
*Situações testadas.* _Sucesso:_ anónimo; com utilizador e palavra-passe; `%20` no caminho; saudação de várias linhas; respostas byte a byte; 120 e 220 juntos; USER aceite sem PASS; servidor sem SIZE; 227 sem parênteses. _Falha:_ ligação recusada; porta de dados fechada; nome inexistente; servidor mudo; fecho a meio do login; 421 na saudação; resposta malformada; 530; 227 inválido; 550; transferência cortada com 226 e com 426; esquema errado; sem caminho; caminho terminado em `/`; CR/LF codificado; porta inválida; nome demasiado longo.

#show raw.where(block: true): set text(size: 9pt)
```
# Exp. 1: captura no tux113
3 ARP   Who has 172.16.110.254? Tell 172.16.110.1
4 ARP   172.16.110.254 is at ec:75:0c:c2:3c:96
5 ICMP  Echo (ping) request  id=0x0535, seq=1, ttl=64
6 ICMP  Echo (ping) reply    id=0x0535, seq=1, ttl=64
# Exp. 2: ping do tux113 para o tux112, antes de haver router
From 193.136.25.81 icmp_seq=5 Packet filtered
5 packets transmitted, 0 received, +1 errors, 100% packet loss
# Exp. 4: rotas finais (route -n, redes das experiências)
tux113  172.16.1.0      172.16.110.254  255.255.255.0   UG    if_e1
        172.16.110.0    0.0.0.0         255.255.255.0   U     if_e1
        172.16.111.0    172.16.110.254  255.255.255.0   UG    if_e1     (Exp. 3)
tux114  172.16.1.0      172.16.111.254  255.255.255.0   UG    if_e2
        172.16.110.0    0.0.0.0         255.255.255.0   U     if_e1
        172.16.111.0    0.0.0.0         255.255.255.0   U     if_e2
tux112  172.16.1.0      172.16.111.254  255.255.255.0   UG    if_e1
        172.16.110.0    172.16.111.253  255.255.255.0   UG    if_e1     (Exp. 3)
        172.16.111.0    0.0.0.0         255.255.255.0   U     if_e1
# Exp. 4: RC (/ip route print)
0 A S  0.0.0.0/0                          172.16.1.254      1
1 ADC  172.16.1.0/24     172.16.1.119     ether1            0
2 A S  172.16.110.0/24                    172.16.111.253    1
3 ADC  172.16.111.0/24   172.16.111.254   ether2            0
# Exp. 4: ping no tux112 com redirects aceites
64 bytes from 172.16.110.1: icmp_seq=1 ttl=63 time=0.501 ms
From 172.16.111.254: icmp_seq=2 Redirect Host(New nexthop: 172.16.111.253)
64 bytes from 172.16.110.1: icmp_seq=2 ttl=63 time=0.406 ms
# Exp. 4: traceroute no tux112 pelo RC
1  172.16.111.254   2  172.16.111.253   3  172.16.110.1
# Exp. 4: ping do tux113 ao servidor FTP, com NAT e sem NAT
3 ICMP  Echo (ping) request  id=0x1329, seq=1, ttl=64
4 ICMP  Echo (ping) reply    id=0x1329, seq=1, ttl=62
3 ICMP  Echo (ping) request  id=0x13bc, seq=1, ttl=64    (sem resposta)
5 ICMP  Echo (ping) request  id=0x13bc, seq=2, ttl=64    (sem resposta)
# Exp. 5: captura no tux113
3  DNS  Standard query 0xd7e4 A ftp.netlab.fe.up.pt
5  DNS  Standard query response 0xd7e4 A ftp.netlab.fe.up.pt A 172.16.1.10
10 DNS  Standard query response 0x0d53 Server failure PTR 10.1.16.172.in-addr.arpa
# Exp. 6: início dos dados no tux113 (bytes de cada trama; segmentos de 1448)
28: 7240   30: 7240                                         -> 10 segmentos
32: 10136  34: 14480  36: 4344                              -> 20 segmentos
38: 2896   40: 17376  42: 14480  44: 23168                  -> 40 segmentos
# Exp. 6: fim das transferências de 6 518 974 464 bytes
tux113 (56604 -> 44527)  4 448 051 832 bytes  426 Transfer aborted
tux112 (53956 -> 40389)  6 518 974 464 bytes  226 Transfer complete
# Exp. 6: janela zero no tux113 (ACK 4116613437 em ambas)
237978 TCP  56604 -> 44527 [ACK] Win=0
237983 TCP  56604 -> 44527 [ACK] Win=105472
```
