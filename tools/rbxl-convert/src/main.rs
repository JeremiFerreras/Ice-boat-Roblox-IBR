// Convierte un lugar binario (.rbxl) en XML (.rbxlx), el formato que entiende tools/place.py.
//
//   cargo run --release --manifest-path tools/rbxl-convert/Cargo.toml -- entrada.rbxl salida.rbxlx
use std::{
    env,
    error::Error,
    fs::File,
    io::{BufReader, BufWriter},
};

fn main() -> Result<(), Box<dyn Error>> {
    let mut args = env::args().skip(1);
    let input = args.next().ok_or("uso: rbxl-to-rbxlx <entrada.rbxl> [salida.rbxlx]")?;
    let output = args.next().unwrap_or_else(|| {
        let stem = input.strip_suffix(".rbxl").unwrap_or(&input);
        format!("{stem}.rbxlx")
    });

    let input_file = BufReader::new(File::open(&input)?);
    let dom = rbx_binary::from_reader(input_file)?;

    // rbx_binary envuelve el lugar en un DataModel. Se serializan sus hijos directos para
    // obtener la misma raíz que espera place.py.
    let roots = dom.root().children().to_vec();
    println!("Decoded {} root instances from {}", roots.len(), input);

    let output_file = BufWriter::new(File::create(&output)?);
    rbx_xml::to_writer_default(output_file, &dom, &roots)?;

    println!("Wrote {}", output);
    Ok(())
}
