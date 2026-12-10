# Interpolações

Neste projeto foi implementado um menu interativo onde é possível mudar opções das interpolações durante a execução, podendo criar pontos novos, mudar a posição dos mesmos, podendo até mesmo simular a animação do personagem percorrendo por esses pontos, podendo mudar o tempo no qual o objeto anda e o tipo de interpolação a se fazer.

Explicação da visualização:
Curvas:
A curva linear passa por todos os pontos e fica com quinas.
A cúbica é uma B-spline uniforme "clamped", suave, que começa no primeiro ponto e termina no último. Os pontos intermediários puxam a curva sem necessariamente tocá-la; ela não é Catmull-Rom.

Visualização: as teclas 1 (linear, laranja), 2 (cúbica, azul) e 3 (as duas juntas) escolhem o que aparece. O ratinho, feito só com formas básicas, segue a curva selecionada com velocidade constante. Ele vai e volta pelo caminho e vira conforme a direção. Espaço pausa e R reinicia.

UTILIZAÇÃO DE IA:
Sugestão de esqueleto de exercício
Implementação do Ratinho no projeto
Esclarecimento de dúvidas