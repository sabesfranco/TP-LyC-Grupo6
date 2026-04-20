echo "Compiling run.txt"
${JAVA_HOME}/bin/java -jar ./target/lyc-compiler-1.0.0.jar ./target/input/test.txt
cp target/output/final.asm target/asm/final.asm
