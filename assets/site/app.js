const canvas = document.getElementById("signal-map");
const context = canvas.getContext("2d");

function resize() {
  canvas.width = window.innerWidth * window.devicePixelRatio;
  canvas.height = window.innerHeight * window.devicePixelRatio;
  context.setTransform(window.devicePixelRatio, 0, 0, window.devicePixelRatio, 0, 0);
}

function draw(time) {
  const width = window.innerWidth;
  const height = window.innerHeight;
  context.clearRect(0, 0, width, height);

  context.strokeStyle = "rgba(79, 215, 211, 0.18)";
  context.lineWidth = 1;

  for (let i = 0; i < 9; i += 1) {
    const y = height * (0.16 + i * 0.09);
    context.beginPath();
    for (let x = -80; x <= width + 80; x += 24) {
      const wave = Math.sin(x * 0.012 + time * 0.001 + i) * 18;
      const drift = Math.cos(time * 0.0007 + i) * 16;
      if (x === -80) context.moveTo(x, y + wave + drift);
      else context.lineTo(x, y + wave + drift);
    }
    context.stroke();
  }

  const points = [
    [0.16, 0.72],
    [0.31, 0.58],
    [0.46, 0.66],
    [0.62, 0.42],
    [0.78, 0.54],
    [0.88, 0.35]
  ];

  context.strokeStyle = "rgba(126, 240, 165, 0.42)";
  context.fillStyle = "rgba(126, 240, 165, 0.9)";
  context.lineWidth = 2;
  context.beginPath();

  points.forEach(([px, py], index) => {
    const x = px * width;
    const y = py * height + Math.sin(time * 0.001 + index) * 8;
    if (index === 0) context.moveTo(x, y);
    else context.lineTo(x, y);
  });

  context.stroke();

  points.forEach(([px, py], index) => {
    const x = px * width;
    const y = py * height + Math.sin(time * 0.001 + index) * 8;
    context.beginPath();
    context.arc(x, y, index === 3 ? 6 : 4, 0, Math.PI * 2);
    context.fill();
  });

  requestAnimationFrame(draw);
}

window.addEventListener("resize", resize);
resize();
requestAnimationFrame(draw);
