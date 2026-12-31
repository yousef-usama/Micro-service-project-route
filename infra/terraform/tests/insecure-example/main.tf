# Never applied. The pipeline checks that Checkov rejects this file.
resource "aws_security_group" "open" {
  name = "open-to-the-world"

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
