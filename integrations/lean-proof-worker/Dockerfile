FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive ELAN_HOME=/opt/elan PATH=/opt/elan/bin:$PATH
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git python3 python3-pip xz-utils && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh -o /tmp/elan-init.sh && sh /tmp/elan-init.sh -y --default-toolchain none && rm /tmp/elan-init.sh
RUN elan default leanprover/lean4:v4.34.0 && lean --version
RUN git init /opt/prover && git -C /opt/prover remote add origin https://github.com/Solizardking/lean-prover.git && git -C /opt/prover fetch --depth 1 origin 63d558844e5f57e4d5025a7ac86c385dc4fddf12 && git -C /opt/prover checkout --detach FETCH_HEAD && pip install --break-system-packages --no-cache-dir /opt/prover
WORKDIR /work
COPY lean-toolchain lakefile.toml SkillPolicy.lean check.py serve.py hosted_check.py test_hosted_check.py ./
RUN python3 -m unittest -v test_hosted_check
ENV ELAN_TOOLCHAIN=leanprover/lean4:v4.34.0
RUN python3 check.py
RUN useradd --system --uid 10001 proofworker
USER 10001
EXPOSE 8080
CMD ["python3", "serve.py"]
